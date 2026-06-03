import { ethers, network, run } from "hardhat";
import * as fs from "fs";
import * as path from "path";

// Base Sepolia testnet USDC (Circle official): https://developers.circle.com/stablecoins/usdc-on-test-networks
const BASE_SEPOLIA_USDC = "0x036CbD53842c5426634e7929541eC2318f3dCF7e";

async function main() {
  const [deployer] = await ethers.getSigners();
  const net = network.name;
  console.log(`\n→ Deploying VancelianVault to ${net}`);
  console.log(`  Deployer: ${deployer.address}`);
  console.log(`  Balance:  ${ethers.formatEther(await ethers.provider.getBalance(deployer.address))} ETH`);

  const asset =
    net === "baseSepolia"
      ? BASE_SEPOLIA_USDC
      : (() => {
          throw new Error(`No default asset configured for network ${net}`);
        })();

  const Vault = await ethers.getContractFactory("VancelianVault");
  const vault = await Vault.deploy(
    asset,
    "Vancelian USD Vault (testnet)",
    "vUSDt",
    deployer.address,
  );
  await vault.waitForDeployment();

  const address = await vault.getAddress();
  console.log(`✓ VancelianVault deployed at ${address}`);

  const out = {
    network: net,
    chainId: Number((await ethers.provider.getNetwork()).chainId),
    asset,
    vault: address,
    deployer: deployer.address,
    deployedAt: new Date().toISOString(),
  };
  const file = path.join(__dirname, "..", "deployments", `${net}.json`);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(out, null, 2));
  console.log(`  Saved → ${file}`);

  if (net === "baseSepolia" && process.env.BASESCAN_API_KEY) {
    console.log("→ Waiting 30s before Basescan verification…");
    await new Promise((r) => setTimeout(r, 30_000));
    try {
      await run("verify:verify", {
        address,
        constructorArguments: [asset, "Vancelian USD Vault (testnet)", "vUSDt", deployer.address],
      });
    } catch (e) {
      console.warn("  Verification failed (you can retry with `npm run verify:base-sepolia`):", e);
    }
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
