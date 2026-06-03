// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {VancelianVault} from "../src/VancelianVault.sol";

contract MockUSDC is ERC20 {
    constructor() ERC20("Mock USDC", "mUSDC") {}
    function mint(address to, uint256 amount) external { _mint(to, amount); }
    function decimals() public pure override returns (uint8) { return 6; }
}

contract VancelianVaultTest is Test {
    VancelianVault vault;
    MockUSDC usdc;

    address admin = makeAddr("admin");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address strategy = makeAddr("strategy");

    function setUp() public {
        usdc = new MockUSDC();
        vault = new VancelianVault(IERC20(address(usdc)), "Vancelian USD Vault", "vUSD", admin);

        vm.startPrank(admin);
        vault.grantRole(vault.KYC_ROLE(), alice);
        vault.grantRole(vault.KYC_ROLE(), bob);
        vm.stopPrank();

        usdc.mint(alice, 10_000e6);
        usdc.mint(bob, 10_000e6);
        usdc.mint(strategy, 1_000_000e6);
    }

    function _deposit(address user, uint256 amount) internal returns (uint256 shares) {
        vm.startPrank(user);
        usdc.approve(address(vault), amount);
        shares = vault.deposit(amount, user);
        vm.stopPrank();
    }

    function test_DepositMintsSharesOneToOneInitially() public {
        uint256 shares = _deposit(alice, 1_000e6);
        assertEq(shares, 1_000e6, "initial share price should be 1:1");
        assertEq(vault.balanceOf(alice), 1_000e6);
        assertEq(vault.totalAssets(), 1_000e6);
    }

    function test_NonKycedDepositReverts() public {
        address charlie = makeAddr("charlie");
        usdc.mint(charlie, 1_000e6);
        vm.startPrank(charlie);
        usdc.approve(address(vault), 1_000e6);
        vm.expectRevert(abi.encodeWithSelector(VancelianVault.NotKyced.selector, charlie));
        vault.deposit(1_000e6, charlie);
        vm.stopPrank();
    }

    function test_KycCanBeDisabled() public {
        address charlie = makeAddr("charlie");
        usdc.mint(charlie, 1_000e6);

        vm.prank(admin);
        vault.setKycRequired(false);

        vm.startPrank(charlie);
        usdc.approve(address(vault), 1_000e6);
        vault.deposit(1_000e6, charlie);
        vm.stopPrank();

        assertEq(vault.balanceOf(charlie), 1_000e6);
    }

    function test_YieldAccrualIncreasesSharePrice() public {
        _deposit(alice, 1_000e6);
        _deposit(bob, 1_000e6);

        // Strategy returns 200 USDC of yield (10% on 2000)
        vm.startPrank(strategy);
        usdc.approve(address(vault), 200e6);
        // Strategy needs MANAGER_ROLE to call accrueYield
        vm.stopPrank();
        vm.prank(admin);
        vault.grantRole(vault.MANAGER_ROLE(), strategy);
        vm.prank(strategy);
        vault.accrueYield(200e6);

        // Each holder owns half; total assets = 2200 → alice's 1000 shares worth ~1100
        assertEq(vault.totalAssets(), 2_200e6);
        assertEq(vault.convertToAssets(1_000e6), 1_100e6);
    }

    function test_PullAndRepayKeepsAccounting() public {
        _deposit(alice, 5_000e6);

        vm.prank(admin);
        vault.pullAssets(strategy, 4_000e6);
        assertEq(usdc.balanceOf(address(vault)), 1_000e6);

        // Strategy returns principal
        vm.startPrank(strategy);
        usdc.approve(address(vault), 4_000e6);
        vm.stopPrank();
        vm.prank(admin);
        vault.grantRole(vault.MANAGER_ROLE(), strategy);
        vm.prank(strategy);
        vault.repayAssets(4_000e6);

        assertEq(vault.totalAssets(), 5_000e6);
    }

    function test_PauseBlocksDeposit() public {
        vm.prank(admin);
        vault.pause();

        vm.startPrank(alice);
        usdc.approve(address(vault), 1_000e6);
        vm.expectRevert();
        vault.deposit(1_000e6, alice);
        vm.stopPrank();
    }

    function test_WithdrawAfterYield() public {
        _deposit(alice, 1_000e6);

        // 10% yield
        vm.prank(admin);
        vault.grantRole(vault.MANAGER_ROLE(), strategy);
        vm.startPrank(strategy);
        usdc.approve(address(vault), 100e6);
        vault.accrueYield(100e6);
        vm.stopPrank();

        uint256 balBefore = usdc.balanceOf(alice);
        vm.prank(alice);
        vault.redeem(vault.balanceOf(alice), alice, alice);
        assertEq(usdc.balanceOf(alice) - balBefore, 1_100e6);
    }

    function testFuzz_DepositWithdrawRoundtrip(uint256 amount) public {
        amount = bound(amount, 1, 9_000e6);
        uint256 sharesBefore = vault.balanceOf(alice);
        uint256 assetsBefore = usdc.balanceOf(alice);

        _deposit(alice, amount);
        uint256 shares = vault.balanceOf(alice) - sharesBefore;

        vm.prank(alice);
        uint256 assetsOut = vault.redeem(shares, alice, alice);

        // With no yield accrued, roundtrip is loss-less (modulo OZ rounding favoring vault)
        assertLe(assetsOut, amount);
        assertGe(assetsOut + 1, amount);
        assertEq(usdc.balanceOf(alice), assetsBefore - (amount - assetsOut));
    }
}
