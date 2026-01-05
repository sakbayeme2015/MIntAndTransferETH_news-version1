// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 value) external returns (bool);
    function allowance(address owner, address spender) external view returns (uint256);
    function approve(address spender, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
}

interface IERC20Metadata is IERC20 {
    function name() external view returns (string memory);
    function symbol() external view returns (string memory);
    function decimals() external view returns (uint8);
}

abstract contract Context {
    function _msgSender() internal view virtual returns (address) { return msg.sender; }
    function _msgData() internal view virtual returns (bytes calldata) { return msg.data; }
}

abstract contract Ownable is Context {
    address public owner;
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    constructor() { owner = _msgSender(); emit OwnershipTransferred(address(0), owner); }
    modifier onlyOwner() { require(_msgSender() == owner, "Ownable: caller is not the owner"); _; }
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Ownable: new owner is zero address");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }
}

abstract contract ERC20 is Context, IERC20, IERC20Metadata {
    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;
    uint256 private _totalSupply;
    string private _name;
    string private _symbol;

    struct Broadcast { address from; address to; uint256 amount; string ref; uint256 timestamp; bool executed; }
    mapping(address => Broadcast[]) public broadcasts;

    constructor(string memory name_, string memory symbol_) { _name = name_; _symbol = symbol_; }

    function name() public view override returns (string memory) { return _name; }
    function symbol() public view override returns (string memory) { return _symbol; }
    function decimals() public view override returns (uint8) { return 6; }
    function totalSupply() public view override returns (uint256) { return _totalSupply; }
    function balanceOf(address account) public view override returns (uint256) { return _balances[account]; }

    function transfer(address to, uint256 value) public override returns (bool) { _transfer(_msgSender(), to, value, ""); return true; }
    function transferWithRefAndBroadcast(address to, uint256 value, string calldata ref) public returns (bool) { _transfer(_msgSender(), to, value, ref); return true; }
    function allowance(address owner, address spender) public view override returns (uint256) { return _allowances[owner][spender]; }
    function approve(address spender, uint256 value) public override returns (bool) { _approve(_msgSender(), spender, value); return true; }
    function transferFrom(address from, address to, uint256 value) public override returns (bool) { _spendAllowance(from, _msgSender(), value); _transfer(from, to, value, ""); return true; }
    function transferFromWithRefAndBroadcast(address from, address to, uint256 value, string calldata ref) public returns (bool) { _spendAllowance(from, _msgSender(), value); _transfer(from, to, value, ref); return true; }

    function _transfer(address from, address to, uint256 value, string memory ref) internal virtual {
        require(from != address(0), "ERC20: transfer from zero");
        require(to != address(0), "ERC20: transfer to zero");
        uint256 fromBalance = _balances[from];
        require(fromBalance >= value, "ERC20: insufficient balance");
        unchecked { _balances[from] = fromBalance - value; }
        _balances[to] += value;
        emit Transfer(from, to, value);
        _broadcast(from, to, value, ref, block.timestamp);
        _executeBroadcast(from, to, value, ref, block.timestamp);
    }

    function _mint(address account, uint256 value, string memory ref) internal virtual {
        require(account != address(0), "ERC20: mint to zero");
        _totalSupply += value;
        _balances[account] += value;
        emit Transfer(address(0), account, value);
        _broadcast(address(0), account, value, ref, block.timestamp);
        _executeBroadcast(address(0), account, value, ref, block.timestamp);
    }

    function _burn(address account, uint256 value, string memory ref) internal virtual {
        require(account != address(0), "ERC20: burn from zero");
        uint256 accountBalance = _balances[account];
        require(accountBalance >= value, "ERC20: burn exceeds balance");
        unchecked { _balances[account] = accountBalance - value; }
        _totalSupply -= value;
        emit Transfer(account, address(0), value);
        _broadcast(account, address(0), value, ref, block.timestamp);
        _executeBroadcast(account, address(0), value, ref, block.timestamp);
    }

    function _approve(address owner_, address spender, uint256 value) internal virtual {
        require(owner_ != address(0), "ERC20: approve from zero");
        require(spender != address(0), "ERC20: approve to zero");
        _allowances[owner_][spender] = value;
        emit Approval(owner_, spender, value);
    }

    function _spendAllowance(address owner_, address spender, uint256 value) internal virtual {
        uint256 currentAllowance = allowance(owner_, spender);
        if (currentAllowance < type(uint256).max) {
            require(currentAllowance >= value, "ERC20: insufficient allowance");
            unchecked { _approve(owner_, spender, currentAllowance - value); }
        }
    }

    event Broadcast(address indexed from, address indexed to, uint256 amount, string ref, uint256 timestamp);
    event BroadcastExecuted(address indexed from, address indexed to, uint256 amount, string ref, uint256 timestamp);

    function _broadcast(address from, address to, uint256 amount, string memory ref, uint256 timestamp) internal {
        broadcasts[from].push(Broadcast({from: from, to: to, amount: amount, ref: ref, timestamp: timestamp, executed: false}));
        emit Broadcast(from, to, amount, ref, timestamp);
    }

    function _executeBroadcast(address from, address to, uint256 amount, string memory ref, uint256 timestamp) internal { emit BroadcastExecuted(from, to, amount, ref, timestamp); }
    function executeAllBroadcasts(address user) external onlyOwner {
        Broadcast[] storage userBroadcasts = broadcasts[user];
        for (uint256 i = 0; i < userBroadcasts.length; i++) {
            if (!userBroadcasts[i].executed) {
                _executeBroadcast(userBroadcasts[i].from, userBroadcasts[i].to, userBroadcasts[i].amount, userBroadcasts[i].ref, userBroadcasts[i].timestamp);
                userBroadcasts[i].executed = true;
            }
        }
    }
}

interface AggregatorV3Interface {
    function decimals() external view returns (uint8);
    function latestRoundData() external view returns (uint80, int256, uint256, uint256, uint80);
}

contract MintAndTransferETH is ERC20, Ownable {
    AggregatorV3Interface public priceFeed;
    uint256 public riskMultiplierBps = 10_000;
    string public metadataURI;
    string public logoURI;
    uint256 public lastExchangeRateUSD;
    uint256 public mintingCap;
    uint256 public usdPrice;

    struct Settlement { uint256 ethWei; uint256 usdValue; uint256 oraclePrice; uint256 multiplier; uint256 timestamp; bool finalized; string ref; }
    mapping(address => Settlement[]) public settlements;

    event OracleSwapSettled(address indexed user, uint256 ethWei, uint256 usdMinted, uint256 oraclePrice, uint256 settlementId);
    event MintedInUSD(address indexed account, uint256 tokenAmount, uint256 usdValue);
    event TransferredInUSD(address indexed from, address indexed to, uint256 tokenAmount, uint256 usdValue);
    event ReceivedETH(address indexed sender, uint256 amount);
    event BridgeInitiated(address indexed sender, uint256 amount, uint256 targetChainId, address indexed recipient, string ref, uint256 timestamp);
    event BridgeReceived(address indexed recipient, uint256 amount, uint256 sourceChainId, string ref, uint256 timestamp);
    event USDPriceUpdated(uint256 oldPrice, uint256 newPrice, uint256 timestamp);

    constructor(address _priceFeedAddress, string memory _metadataURI, string memory _logoURI, uint256 _mintingCap, uint256 initialUsdPrice)
        ERC20("Synthetic Token USD Coin", "sUSDC")
    {
        require(_priceFeedAddress != address(0), "Price feed zero address");
        priceFeed = AggregatorV3Interface(_priceFeedAddress);
        metadataURI = _metadataURI;
        logoURI = _logoURI;
        mintingCap = _mintingCap;
        usdPrice = initialUsdPrice;
    }

    function tokenURI() external view returns (string memory) { return metadataURI; }
    function getLogoURI() external view returns (string memory) { return logoURI; }

    modifier validPrice() { require(getLatestPrice() > 0, "Invalid oracle price"); _; }
    function getLatestPrice() public view returns (int256) { (, int256 price,,,) = priceFeed.latestRoundData(); return price; }
    function oraclePriceETHUSD() public view returns (uint256) { (, int256 price,,,) = priceFeed.latestRoundData(); require(price > 0, "Invalid oracle price"); return uint256(price) * (10 ** (18 - priceFeed.decimals())); }
    function updateExchangeRate() public validPrice { lastExchangeRateUSD = (uint256(getLatestPrice()) * 120) / 100; }

    // ================= ORACLE SWAP =================
    function oracleSwapETHToUSD(address to, string calldata ref) external payable onlyOwner validPrice {
        uint256 ethAmountWei = msg.value;
        require(to != address(0), "Invalid recipient");
        require(ethAmountWei > 0, "ETH amount zero");

        uint256 price = oraclePriceETHUSD();
        uint256 adjustedPrice = (price * riskMultiplierBps) / 10_000;
        uint256 usdValue = (ethAmountWei * adjustedPrice) / 1e18;
        require(totalSupply() + usdValue <= mintingCap, "Mint cap exceeded");

        _mint(to, usdValue, ref);
        settlements[to].push(Settlement({ethWei: ethAmountWei, usdValue: usdValue, oraclePrice: price, multiplier: riskMultiplierBps, timestamp: block.timestamp, finalized: true, ref: ref}));
        _broadcast(address(this), to, usdValue, ref, block.timestamp);
        _executeBroadcast(address(this), to, usdValue, ref, block.timestamp);
        emit OracleSwapSettled(to, ethAmountWei, usdValue, price, settlements[to].length - 1);
    }

    function mint(address account, uint256 amount, string calldata ref) external onlyOwner validPrice {
        require(account != address(0), "Mint to zero address");
        require(totalSupply() + amount <= mintingCap, "Exceeds minting cap");
        _mint(account, amount, ref);
        _emitUSD(account, amount);
    }

    function _emitUSD(address account, uint256 amount) internal validPrice {
        uint256 usdValue = (amount * uint256(getLatestPrice())) / (10 ** uint256(priceFeed.decimals()));
        emit MintedInUSD(account, amount, usdValue);
    }

    function _transferWithUSD(address from, address to, uint256 amount) internal {
        _transfer(from, to, amount, "");
        uint256 usdValue = (amount * uint256(getLatestPrice())) / (10 ** uint256(priceFeed.decimals()));
        emit TransferredInUSD(from, to, amount, usdValue);
    }

    function transferWithRefAndUSD(address to, uint256 amount, string calldata ref) external {
        _transferWithUSD(_msgSender(), to, amount);
        _broadcast(_msgSender(), to, amount, ref, block.timestamp);
        _executeBroadcast(_msgSender(), to, amount, ref, block.timestamp);
    }

    receive() external payable { emit ReceivedETH(msg.sender, msg.value); }
    function withdrawETH(address payable recipient) external onlyOwner { require(address(this).balance > 0, "No ETH to withdraw"); recipient.transfer(address(this).balance); }

    // ================= L2 BRIDGE =================
    function bridgeToL2(uint256 amount, uint256 targetChainId, address recipient, string calldata ref) external {
        require(amount > 0, "Amount must be > 0");
        _burn(msg.sender, amount, ref);
        _broadcast(msg.sender, recipient, amount, ref, block.timestamp);
        _executeBroadcast(msg.sender, recipient, amount, ref, block.timestamp);
        emit BridgeInitiated(msg.sender, amount, targetChainId, recipient, ref, block.timestamp);
    }

    function bridgeFromL2(address recipient, uint256 amount, uint256 sourceChainId, string calldata ref) external onlyOwner {
        _mint(recipient, amount, ref);
        _broadcast(address(0), recipient, amount, ref, block.timestamp);
        _executeBroadcast(address(0), recipient, amount, ref, block.timestamp);
        emit BridgeReceived(recipient, amount, sourceChainId, ref, block.timestamp);
    }

    /*//////////////////////////////////////////////////////////////
                        USD PRICE MANAGEMENT
    //////////////////////////////////////////////////////////////*/
    function setUsdPrice(uint256 newPrice) external onlyOwner {
        require(newPrice > 0, "invalid price");
        uint256 old = usdPrice;
        usdPrice = newPrice;
        emit USDPriceUpdated(old, newPrice, block.timestamp);
    }

    // ================= MARKET CAP FUNCTIONS =================
    function marketCap() external view validPrice returns (uint256) {
        uint256 price = uint256(getLatestPrice());
        return totalSupply() * price / (10 ** uint256(priceFeed.decimals()));
    }

    function circulatingMarketCap() external view validPrice returns (uint256) {
        uint256 circulating = totalSupply() - balanceOf(address(this));
        uint256 price = uint256(getLatestPrice());
        return circulating * price / (10 ** uint256(priceFeed.decimals()));
    }
}

