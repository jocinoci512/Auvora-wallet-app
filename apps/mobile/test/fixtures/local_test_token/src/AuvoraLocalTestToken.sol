// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// Local Anvil token. It is not Tether and must never be used on mainnet.
contract AuvoraLocalTestToken {
    string public constant name = "Auvora Local Test Token";
    string public constant symbol = "tUSDT";
    uint8 public constant decimals = 6;
    mapping(address => uint256) public balanceOf;

    event Transfer(address indexed from, address indexed to, uint256 value);

    constructor(address holder) {
        uint256 supply = 1_000_000 * 10 ** 6;
        balanceOf[holder] = supply;
        emit Transfer(address(0), holder, supply);
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(to != address(0), "recipient");
        require(balanceOf[msg.sender] >= amount, "balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }
}
