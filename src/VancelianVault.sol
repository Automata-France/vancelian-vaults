// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.24;

import {ERC4626} from "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

/// @title VancelianVault — ERC-4626 bearer-token vault (testnet first jet)
/// @notice Off-chain manager pulls assets to deploy yield strategies and pushes
///         accrued yield back via `accrueYield`. Shares price = totalAssets / totalSupply.
/// @dev Not upgradeable on purpose — this is a first iteration to play on Base Sepolia.
///      Production version should use UUPS proxy + multisig owner + external audit.
contract VancelianVault is ERC4626, AccessControl, Pausable {
    using SafeERC20 for IERC20;

    bytes32 public constant MANAGER_ROLE = keccak256("MANAGER_ROLE");
    bytes32 public constant KYC_ROLE = keccak256("KYC_ROLE");

    /// @notice If true, only addresses with KYC_ROLE can deposit/mint.
    bool public kycRequired;

    event KycRequiredUpdated(bool required);
    event YieldAccrued(uint256 amount);
    event AssetsPulled(address indexed to, uint256 amount);
    event AssetsRepaid(address indexed from, uint256 amount);

    error NotKyced(address account);

    constructor(
        IERC20 asset_,
        string memory name_,
        string memory symbol_,
        address admin
    ) ERC4626(asset_) ERC20(name_, symbol_) {
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(MANAGER_ROLE, admin);
        kycRequired = true;
    }

    // ============ Admin ============

    function setKycRequired(bool required) external onlyRole(DEFAULT_ADMIN_ROLE) {
        kycRequired = required;
        emit KycRequiredUpdated(required);
    }

    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    /// @notice Manager pulls idle assets to deploy yield strategy off-chain.
    function pullAssets(address to, uint256 amount) external onlyRole(MANAGER_ROLE) {
        IERC20(asset()).safeTransfer(to, amount);
        emit AssetsPulled(to, amount);
    }

    /// @notice Manager repays principal back to the vault (no share dilution — totalAssets up).
    function repayAssets(uint256 amount) external onlyRole(MANAGER_ROLE) {
        IERC20(asset()).safeTransferFrom(msg.sender, address(this), amount);
        emit AssetsRepaid(msg.sender, amount);
    }

    /// @notice Manager pushes yield back. Increases share price.
    /// @dev Caller must approve `amount` of underlying to the vault.
    function accrueYield(uint256 amount) external onlyRole(MANAGER_ROLE) {
        IERC20(asset()).safeTransferFrom(msg.sender, address(this), amount);
        emit YieldAccrued(amount);
    }

    // ============ Hooks ============

    function _deposit(
        address caller,
        address receiver,
        uint256 assets,
        uint256 shares
    ) internal override whenNotPaused {
        if (kycRequired && !hasRole(KYC_ROLE, receiver)) revert NotKyced(receiver);
        super._deposit(caller, receiver, assets, shares);
    }

    function _withdraw(
        address caller,
        address receiver,
        address owner,
        uint256 assets,
        uint256 shares
    ) internal override whenNotPaused {
        super._withdraw(caller, receiver, owner, assets, shares);
    }

    /// @notice Reports virtual total assets = balance held + outstanding (pulled but not repaid).
    /// @dev For first-jet simplicity we only count on-chain balance. A future version should
    ///      track outstanding off-chain capital via an oracle / manager-attested value.
    function totalAssets() public view override returns (uint256) {
        return IERC20(asset()).balanceOf(address(this));
    }

    // ============ Decimals ============

    function decimals() public view override(ERC4626, ERC20) returns (uint8) {
        return ERC4626.decimals();
    }
}
