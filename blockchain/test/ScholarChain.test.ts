import { expect } from "chai";
import { network } from "hardhat";

const { ethers, networkHelpers } = await network.create();

const id = (s: string) => ethers.id(s);
const WHY = id("REASON");
const REF = id("PAY-1");
const DEADLINE = 4_000_000_000;

async function setup() {
  const [admin, gov, uni, college, auditor, operator, student, student2] = await ethers.getSigners();
  const c: any = await ethers.deployContract("ScholarChain", [admin.address]);
  for (const [role, who] of [
    ["GOVERNMENT_ROLE", gov], ["UNIVERSITY_ROLE", uni], ["COLLEGE_ROLE", college],
    ["AUDITOR_ROLE", auditor], ["PAYMENT_OPERATOR_ROLE", operator],
  ] as const) {
    await c.grantRole(id(role), who.address);
  }
  // income <= 250000, marks >= 60%, attendance >= 75%, budget for ONE student
  await c.connect(gov).createScheme("Merit", 250000, 6000, 7500, 1000, 1000, DEADLINE);
  return { c, admin, gov, uni, college, auditor, operator, student, student2 };
}
const deploy = () => networkHelpers.loadFixture(setup);

async function submitted() {
  const x = await deploy();
  await x.c.connect(x.student).submitApplication(1, "cid-1");
  return x;
}

async function verified(income = 150000, marks = 8200, attendance = 9200) {
  const x = await submitted();
  await x.c.connect(x.college).submitCollegeVerification(1, id("S1"), attendance);
  await x.c.connect(x.uni).submitUniversityVerification(1, marks);
  await x.c.connect(x.gov).submitGovernmentVerification(1, income);
  return x;
}

async function approved() {
  const x = await verified();
  await x.c.connect(x.gov).evaluateEligibility(1);
  await x.c.connect(x.gov).approveApplication(1);
  return x;
}

// enum positions from ScholarTypes.sol
const Status = { Submitted: 1n, GovernmentVerified: 4n, Eligible: 5n, Approved: 6n, FundReleased: 7n, Rejected: 8n, NeedsCorrection: 9n };

describe("ScholarChain", () => {
  describe("happy path", () => {
    it("goes from application to funds released", async () => {
      const { c, gov, operator } = await approved();
      await c.connect(gov).initiatePayment(1, REF);
      await expect(c.connect(operator).confirmPayment(1, REF)).to.emit(c, "FundsReleased").withArgs(1, REF, 1000);
      expect((await c.getApplication(1)).status).to.equal(Status.FundReleased);
    });
  });

  describe("access control", () => {
    it("refuses every privileged call from a student", async () => {
      const { c, student } = await submitted();
      const s = c.connect(student);
      const calls = [
        () => s.createScheme("x", 1, 1, 1, 1, 1, DEADLINE),
        () => s.setSchemeStatus(1, 1),
        () => s.submitCollegeVerification(1, id("S1"), 9000),
        () => s.submitUniversityVerification(1, 9000),
        () => s.submitGovernmentVerification(1, 1),
        () => s.evaluateEligibility(1),
        () => s.approveApplication(1),
        () => s.revokeApproval(1, WHY),
        () => s.placeAuditHold(1, WHY),
        () => s.resolveAuditHold(1, WHY),
        () => s.initiatePayment(1, REF),
        () => s.confirmPayment(1, REF),
        () => s.failPayment(1, REF, WHY),
      ];
      for (const call of calls) {
        await expect(call()).to.be.revertedWithCustomError(c, "AccessControlUnauthorizedAccount");
      }
      await expect(s.rejectApplication(1, WHY)).to.be.revertedWith("Not an institution");
      await expect(s.requestCorrection(1, WHY)).to.be.revertedWith("Not an institution");
    });

    it("keeps one role per wallet, including the admin", async () => {
      const { c, admin, gov } = await deploy();
      await expect(c.grantRole(id("GOVERNMENT_ROLE"), admin.address)).to.be.revertedWithCustomError(c, "RoleConflict");
      await expect(c.grantRole(id("AUDITOR_ROLE"), gov.address)).to.be.revertedWithCustomError(c, "RoleConflict");
      await c.revokeRole(id("GOVERNMENT_ROLE"), gov.address);
      await c.grantRole(id("AUDITOR_ROLE"), gov.address);
    });

    it("lets only the admin grant roles", async () => {
      const { c, gov, student } = await deploy();
      await expect(c.connect(gov).grantRole(id("COLLEGE_ROLE"), student.address))
        .to.be.revertedWithCustomError(c, "AccessControlUnauthorizedAccount");
    });

    it("stops officials from applying", async () => {
      const { c, college } = await deploy();
      await expect(c.connect(college).submitApplication(1, "cid")).to.be.revertedWith("Officials cannot apply");
    });
  });

  describe("eligibility", () => {
    it("accepts values exactly on the limits", async () => {
      const { c, gov } = await verified(250000, 6000, 7500);
      await c.connect(gov).evaluateEligibility(1);
      expect((await c.getApplication(1)).status).to.equal(Status.Eligible);
    });

    for (const [name, income, marks, attendance] of [
      ["income", 250001, 6000, 7500],
      ["marks", 250000, 5999, 7500],
      ["attendance", 250000, 6000, 7499],
    ] as const) {
      it(`fails when ${name} is just past the limit`, async () => {
        const { c, gov } = await verified(income, marks, attendance);
        await expect(c.connect(gov).evaluateEligibility(1)).to.emit(c, "EligibilityEvaluated").withArgs(1, false);
        await expect(c.connect(gov).approveApplication(1)).to.be.revertedWith("Not eligible");
      });
    }

    it("enforces the verification order", async () => {
      const { c, uni, gov } = await submitted();
      await expect(c.connect(uni).submitUniversityVerification(1, 9000)).to.be.revertedWith("Wrong stage");
      await expect(c.connect(gov).submitGovernmentVerification(1, 1)).to.be.revertedWith("Wrong stage");
    });

    it("makes later stages repeat after an update", async () => {
      const { c, college, gov } = await verified();
      await c.connect(college).submitCollegeVerification(1, id("S1"), 8000);
      await expect(c.connect(gov).evaluateEligibility(1)).to.be.revertedWith("Not ready");
    });
  });

  describe("release conditions", () => {
    it("needs approval first", async () => {
      const { c, gov } = await verified();
      await c.connect(gov).evaluateEligibility(1);
      await expect(c.connect(gov).initiatePayment(1, REF)).to.be.revertedWith("Not approved");
    });

    it("is blocked by an audit hold until resolved", async () => {
      const { c, gov, auditor } = await approved();
      await c.connect(auditor).placeAuditHold(1, WHY);
      await expect(c.connect(gov).initiatePayment(1, REF)).to.be.revertedWith("On audit hold");
      await c.connect(gov).resolveAuditHold(1, WHY);
      await c.connect(gov).initiatePayment(1, REF);
    });

    it("is blocked while the scheme is paused", async () => {
      const { c, gov } = await approved();
      await c.connect(gov).setSchemeStatus(1, 1);
      await expect(c.connect(gov).initiatePayment(1, REF)).to.be.revertedWith("Scheme paused");
    });

    it("cannot pay twice", async () => {
      const { c, gov, operator } = await approved();
      await c.connect(gov).initiatePayment(1, REF);
      await expect(c.connect(gov).initiatePayment(1, id("PAY-2"))).to.be.revertedWith("Already initiated");
      await c.connect(operator).confirmPayment(1, REF);
      await expect(c.connect(operator).confirmPayment(1, REF)).to.be.revertedWith("No such pending payment");
      await expect(c.connect(gov).initiatePayment(1, id("PAY-2"))).to.be.revertedWith("Not approved");
    });
  });

  describe("other paths", () => {
    it("allows resubmission after rejection", async () => {
      const { c, college, student } = await submitted();
      await c.connect(college).rejectApplication(1, WHY);
      expect((await c.getApplication(1)).status).to.equal(Status.Rejected);
      await c.connect(student).resubmitApplication(1, "cid-2");
      expect((await c.getApplication(1)).status).to.equal(Status.Submitted);
    });

    it("allows resubmission after a correction request", async () => {
      const { c, college, student } = await submitted();
      await c.connect(college).requestCorrection(1, WHY);
      expect((await c.getApplication(1)).status).to.equal(Status.NeedsCorrection);
      await c.connect(student).resubmitApplication(1, "cid-2");
    });

    it("blocks a second wallet with the same student hash", async () => {
      const { c, college, student2 } = await verified();
      await c.connect(student2).submitApplication(1, "cid-x");
      await expect(c.connect(college).submitCollegeVerification(2, id("S1"), 9000))
        .to.be.revertedWith("Duplicate claim");
    });

    it("frees the budget when approval is revoked", async () => {
      const { c, gov } = await approved();
      await c.connect(gov).revokeApproval(1, WHY);
      expect((await c.getScheme(1)).committed).to.equal(0n);
      expect((await c.getApplication(1)).status).to.equal(Status.Eligible);
    });

    it("retries a failed payment with a new reference", async () => {
      const { c, gov, operator } = await approved();
      await c.connect(gov).initiatePayment(1, REF);
      await c.connect(operator).failPayment(1, REF, WHY);
      await expect(c.connect(gov).initiatePayment(1, REF)).to.be.revertedWith("Bad reference");
      await c.connect(gov).initiatePayment(1, id("PAY-2"));
    });

    it("refuses approval beyond the budget", async () => {
      const { c, gov, uni, college, student2 } = await approved();
      await c.connect(student2).submitApplication(1, "cid-x");
      await c.connect(college).submitCollegeVerification(2, id("S2"), 9000);
      await c.connect(uni).submitUniversityVerification(2, 9000);
      await c.connect(gov).submitGovernmentVerification(2, 100000);
      await c.connect(gov).evaluateEligibility(2);
      await expect(c.connect(gov).approveApplication(2)).to.be.revertedWith("Budget exhausted");
    });
  });
});
