# 🏦 Bitcoin-Backed Savings DAO

A decentralized autonomous organization (DAO) that allows users to lock BTC (STX tokens) and earn interest through a community-governed savings mechanism.

## 🚀 Features

- 💰 **Deposit & Lock**: Lock your STX tokens for a specified period
- 📈 **Earn Interest**: Accumulate interest based on current DAO-set rates
- 🗳️ **DAO Governance**: Vote on proposals to change interest rates and other parameters
- 💎 **Voting Power**: Your locked amount determines your voting influence
- 🔒 **Time-locked Withdrawals**: Secure withdrawal system with lock periods
- 📊 **Transparent Stats**: View contract statistics and your position

## 📋 Contract Functions

### 💳 User Functions

#### `deposit-btc`
Lock STX tokens to start earning interest
```clarity
(contract-call? .Bitcoin-Backed-Savings-DAO deposit-btc amount lock-blocks)
```
- `amount`: Amount of STX to deposit (in microSTX)
- `lock-blocks`: Number of blocks to lock funds

#### `withdraw-btc`
Withdraw your locked tokens after lock period expires
```clarity
(contract-call? .Bitcoin-Backed-Savings-DAO withdraw-btc amount)
```

#### `claim-interest`
Claim accumulated interest rewards
```clarity
(contract-call? .Bitcoin-Backed-Savings-DAO claim-interest)
```

### 🏛️ DAO Functions

#### `create-proposal`
Create a new governance proposal
```clarity
(contract-call? .Bitcoin-Backed-Savings-DAO create-proposal "interest-rate" new-rate "Description")
```

#### `vote-on-proposal`
Vote on active proposals
```clarity
(contract-call? .Bitcoin-Backed-Savings-DAO vote-on-proposal proposal-id true)
```

#### `execute-proposal`
Execute a passed proposal after voting period
```clarity
(contract-call? .Bitcoin-Backed-Savings-DAO execute-proposal proposal-id)
```

### 📊 Read-Only Functions

- `get-user-deposit`: View user's deposit information
- `get-user-voting-power`: Check voting power
- `get-proposal`: View proposal details
- `get-contract-stats`: Overall contract statistics
- `calculate-pending-interest`: Calculate claimable interest
- `get-current-interest-rate`: Current interest rate (basis points)

## 🛠️ Usage Example

1. **Deploy the contract** using Clarinet
2. **Deposit tokens**:
   ```clarity
   (contract-call? .Bitcoin-Backed-Savings-DAO deposit-btc u1000000 u1440)
   ```
3. **Create a proposal** to change interest rate:
   ```clarity
   (contract-call? .Bitcoin-Backed-Savings-DAO create-proposal "interest-rate" u750 "Increase rate to 0.75%")
   ```
4. **Vote on the proposal**:
   ```clarity
   (contract-call? .Bitcoin-Backed-Savings-DAO vote-on-proposal u1 true)
   ```
5. **Claim interest** periodically:
   ```clarity
   (contract-call? .Bitcoin-Backed-Savings-DAO claim-interest)
   ```

## ⚙️ Configuration

- **Initial Interest Rate**: 0.5% (500 basis points)
- **Voting Period**: 1440 blocks (~10 days)
- **Minimum Quorum**: 50% of total locked tokens
- **Interest Calculation**: Per block basis

## 🔐 Security Features

- Time-locked withdrawals prevent immediate exits
- Voting power tied to locked amounts prevents governance attacks
- Emergency withdrawal function for contract owner
- Input validation on all public functions

## 📈 Interest Calculation

Interest is calculated per block based on:
- Your locked amount
- Current interest rate (set by DAO)
- Blocks since last claim

Formula: `(amount × rate × blocks) / 1,000,000`

## 🎯 Governance

The DAO can vote on:
- Interest rate changes
- Lock period modifications
- Treasury management decisions
- Protocol upgrades

Voting power is proportional to your locked token amount, ensuring stakeholders have appropriate influence.

## 🚨 Important Notes

- Tokens are locked for the specified period - early withdrawal is not possible
- Interest rates are subject to DAO governance votes
- Always verify contract addresses before interacting
- This is experimental software - use at your own risk

---

Built with ❤️ using Clarity and Stacks blockchain
```

**Git Commit Message:**
```
feat: implement Bitcoin-Backed Savings DAO with interest earning and governance
```

**GitHub Pull Request Title:**
```
🏦 Add Bitcoin-Backed Savings DAO Smart Contract
```

**GitHub Pull Request Description:**
```
## 🎯 Summary
This PR introduces a Bitcoin-Backed Savings DAO smart contract that enables users to lock STX tokens, earn interest, and participate in decentralized governance.

## ✨ Features Added
- **Deposit/Withdrawal System**: Time-locked token deposits with interest accr
