import { network } from "hardhat";

const { ethers } = await network.create();
const signers = await ethers.getSigners();
const admin = signers[0];

// On Besu set these env vars; on the local simulated chain test accounts are used.
const roles = [
  ["GOVERNMENT_ROLE", "GOV_ADDRESS"],
  ["UNIVERSITY_ROLE", "UNIVERSITY_ADDRESS"],
  ["COLLEGE_ROLE", "COLLEGE_ADDRESS"],
  ["AUDITOR_ROLE", "AUDITOR_ADDRESS"],
  ["PAYMENT_OPERATOR_ROLE", "PAYMENT_OPERATOR_ADDRESS"],
] as const;

const holders = roles.map(([role, env], i) => {
  const address = process.env[env] ?? signers[i + 1]?.address;
  if (!address) throw new Error(`Set ${env}`);
  return { role, address };
});

const app = await ethers.deployContract("ScholarChain", [admin.address]);
await app.waitForDeployment();
console.log("ScholarChain:", await app.getAddress());

for (const { role, address } of holders) {
  const tx = await app.grantRole(ethers.id(role), address);
  await tx.wait();
  console.log(role, "->", address);
}