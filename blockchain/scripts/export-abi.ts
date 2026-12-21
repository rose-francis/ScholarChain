import { mkdirSync, readFileSync, writeFileSync } from "node:fs";

// Run after `npx hardhat build`. artifacts/ is git-ignored, so copy the ABI out.
const artifact = JSON.parse(readFileSync("artifacts/contracts/ScholarChain.sol/ScholarChain.json", "utf8"));
mkdirSync("handover", { recursive: true });
writeFileSync("handover/ScholarChain.abi.json", JSON.stringify(artifact.abi, null, 2) + "\n");
console.log("Wrote handover/ScholarChain.abi.json");
