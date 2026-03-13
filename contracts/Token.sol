pragma solidity 0.7.0;

import "./IERC20.sol";
import "./IMintableToken.sol";
import "./IDividends.sol";
import "./SafeMath.sol";

contract Token is IERC20, IMintableToken, IDividends {
  // ------------------------------------------ //
  // ----- BEGIN: DO NOT EDIT THIS SECTION ---- //
  // ------------------------------------------ //
  using SafeMath for uint256;
  uint256 public totalSupply;
  uint256 public decimals = 18;
  string public name = "Test token";
  string public symbol = "TEST";
  mapping (address => uint256) public balanceOf;
  // ------------------------------------------ //
  // ----- END: DO NOT EDIT THIS SECTION ------ //  
  // ------------------------------------------ //

  mapping(address => mapping(address => uint256)) private _allowances;
  mapping(address => uint256) private _withdrawableDividends;

  // Holds the list of addresses with non-zero token balance.
  address[] private _tokenHolders;
  // Index is stored as (actualIndex + 1) so zero can represent "not present".
  mapping(address => uint256) private _holderIndexPlusOne;

  event Transfer(address indexed from, address indexed to, uint256 value);
  event Approval(address indexed owner, address indexed spender, uint256 value);

  function _syncHolder(address holder) internal {
    uint256 bal = balanceOf[holder];
    uint256 indexPlusOne = _holderIndexPlusOne[holder];

    if (bal > 0) {
      if (indexPlusOne == 0) {
        _tokenHolders.push(holder);
        _holderIndexPlusOne[holder] = _tokenHolders.length;
      }
      return;
    }

    if (indexPlusOne != 0) {
      uint256 index = indexPlusOne.sub(1);
      uint256 lastIndex = _tokenHolders.length.sub(1);

      if (index != lastIndex) {
        address lastHolder = _tokenHolders[lastIndex];
        _tokenHolders[index] = lastHolder;
        _holderIndexPlusOne[lastHolder] = indexPlusOne;
      }

      _tokenHolders.pop();
      _holderIndexPlusOne[holder] = 0;
    }
  }

  function _transferTokens(address from, address to, uint256 value) internal {
    require(to != address(0), "Token: transfer to the zero address");
    require(balanceOf[from] >= value, "Token: insufficient balance");

    if (value == 0 || from == to) {
      return;
    }

    balanceOf[from] = balanceOf[from].sub(value);
    balanceOf[to] = balanceOf[to].add(value);

    _syncHolder(from);
    _syncHolder(to);
  }

  // IERC20

  function allowance(address owner, address spender) external view override returns (uint256) {
    return _allowances[owner][spender];
  }

  function transfer(address to, uint256 value) external override returns (bool) {
    _transferTokens(msg.sender, to, value);
    emit Transfer(msg.sender, to, value);
    return true;
  }

  function approve(address spender, uint256 value) external override returns (bool) {
    _allowances[msg.sender][spender] = value;
    emit Approval(msg.sender, spender, value);
    return true;
  }

  function transferFrom(address from, address to, uint256 value) external override returns (bool) {
    _allowances[from][msg.sender] = _allowances[from][msg.sender].sub(value, "Token: insufficient allowance");
    _transferTokens(from, to, value);
    emit Transfer(from, to, value);
    emit Approval(from, msg.sender, _allowances[from][msg.sender]);
    return true;
  }

  // IMintableToken

  function mint() external payable override {
    require(msg.value > 0, "Token: no ETH supplied");

    balanceOf[msg.sender] = balanceOf[msg.sender].add(msg.value);
    totalSupply = totalSupply.add(msg.value);

    _syncHolder(msg.sender);
    emit Transfer(address(0), msg.sender, msg.value);
  }

  function burn(address payable dest) external override {
    uint256 amount = balanceOf[msg.sender];

    if (amount == 0) {
      return;
    }

    balanceOf[msg.sender] = 0;
    totalSupply = totalSupply.sub(amount);

    _syncHolder(msg.sender);

    (bool success, ) = dest.call{value: amount}("");
    require(success, "Token: ETH transfer failed");

    emit Transfer(msg.sender, address(0), amount);
  }

  // IDividends

  function getNumTokenHolders() external view override returns (uint256) {
    return _tokenHolders.length;
  }

  function getTokenHolder(uint256 index) external view override returns (address) {
    if (index == 0 || index > _tokenHolders.length) {
      return address(0);
    }

    return _tokenHolders[index.sub(1)];
  }

  function recordDividend() external payable override {
    require(msg.value > 0, "Token: no ETH supplied");
    require(totalSupply > 0, "Token: no token supply");

    uint256 holderCount = _tokenHolders.length;
    for (uint256 i = 0; i < holderCount; i = i.add(1)) {
      address holder = _tokenHolders[i];
      uint256 payout = msg.value.mul(balanceOf[holder]).div(totalSupply);
      if (payout > 0) {
        _withdrawableDividends[holder] = _withdrawableDividends[holder].add(payout);
      }
    }
  }

  function getWithdrawableDividend(address payee) external view override returns (uint256) {
    return _withdrawableDividends[payee];
  }

  function withdrawDividend(address payable dest) external override {
    uint256 amount = _withdrawableDividends[msg.sender];

    if (amount == 0) {
      return;
    }

    _withdrawableDividends[msg.sender] = 0;
    (bool success, ) = dest.call{value: amount}("");
    require(success, "Token: ETH transfer failed");
  }
}