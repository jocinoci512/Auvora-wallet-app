// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

/// Disposable local-chain token. The symbol is tUSDT so it cannot be mistaken
/// for official USDT. Compiled for London so older Tron virtual machines accept it.
contract AuvoraLocalTestToken {
  string public constant name = "Auvora Local Test Token";
  string public constant symbol = "tUSDT";
  uint8 public constant decimals = 6;
  mapping(address => uint256) public balanceOf;
  event Transfer(address indexed from, address indexed to, uint256 value);

  constructor(address holder) {
    uint256 amount = 1000000 * 10 ** 6;
    balanceOf[holder] = amount;
    emit Transfer(address(0), holder, amount);
  }

  function transfer(address to, uint256 amount) external returns (bool) {
    balanceOf[msg.sender] -= amount;
    balanceOf[to] += amount;
    emit Transfer(msg.sender, to, amount);
    return true;
  }
}
