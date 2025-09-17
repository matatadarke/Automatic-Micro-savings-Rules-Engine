# 💰 Automatic Micro-savings Rules Engine

A smart contract that automatically splits your income into savings buckets and locks them for yield generation! 🚀

## 🌟 Features

- 📊 **Automatic Income Splitting**: Set percentage rules for emergency, investment, and goal savings
- 🔒 **Time-locked Savings**: Lock your savings for specified periods to earn yield
- 💎 **Multiple Buckets**: Create and manage multiple savings buckets with custom names
- 📈 **Yield Generation**: Earn rewards on locked savings based on lock duration
- ⚡ **Auto-staking**: Automatically stake savings when depositing income
- 🎯 **Customizable Rules**: Set your own saving percentages and lock periods

## 📋 Contract Functions

### Core Setup
- `set-savings-rule` - Configure your automatic savings percentages and preferences
- `create-bucket` - Create named savings buckets with specific allocation percentages

### Income Management
- `deposit-income` - Automatically split and allocate income based on your rules
- `lock-bucket` - Lock a bucket for a specified number of blocks to earn yield

### Withdrawals & Yields
- `unlock-and-withdraw` - Withdraw from unlocked buckets
- `claim-yield` - Claim earned yield from locked buckets

### Read-only Functions
- `get-bucket` - View bucket details
- `get-user-buckets` - View all your bucket IDs
- `get-savings-rule` - View your current savings configuration
- `get-bucket-yield` - Calculate potential yield for a bucket

## 🚀 Quick Start

### 1. Set Your Savings Rules
```clarity
(contract-call? .automatic-micro-savings-rules-engine set-savings-rule 
  u30  ;; 30% emergency fund
  u50  ;; 50% investment
  u20  ;; 20% goals
  true ;; auto-stake enabled
  u144 ;; minimum lock period (144 blocks ≈ 1 day)
)
```

### 2. Create Savings Buckets
```clarity
(contract-call? .automatic-micro-savings-rules-engine create-bucket "Emergency Fund" u30)
(contract-call? .automatic-micro-savings-rules-engine create-bucket "Investment" u50)
(contract-call? .automatic-micro-savings-rules-engine create-bucket "Vacation Goal" u20)
```

### 3. Deposit Income
```clarity
(contract-call? .automatic-micro-savings-rules-engine deposit-income u1000000) ;; 1 STX
```

### 4. Lock for Yield
```clarity
(contract-call? .automatic-micro-savings-rules-engine lock-bucket u2 u1008) ;; Lock bucket 2 for ~1 week
```

### 5. Claim Rewards
```clarity
(contract-call? .automatic-micro-savings-rules-engine claim-yield u2)
```

## 💡 How It Works

1. **Set Rules**: Define what percentage of income goes to emergency, investment, and goals
2. **Auto-Split**: When you deposit income, it's automatically allocated according to your rules
3. **Lock & Earn**: Lock buckets for time periods to earn yield (0.5% base rate)
4. **Compound Growth**: Reinvest yields or withdraw as needed

## 📊 Yield Calculation

Yield = `(Balance × Yield Rate × Locked Blocks) / 1,000,000`

- Base yield rate: 0.05% (500 basis points)
- Calculated per block locked
- Longer locks = higher total yields! 📈

## 🔐 Security Features

- ✅ Owner-only bucket access
- ✅ Time-lock enforcement
- ✅ Balance validation
- ✅ Percentage limits (max 100%)
- ✅ Locked fund protection

## 🛠️ Development

### Prerequisites
- Clarinet installed
- Stacks CLI

### Testing
```bash
clarinet test
```

### Deploy
```bash
clarinet deploy
```

## 📝 Example Scenarios

### 🏠 **Conservative Saver**
- 50% Emergency Fund (unlocked)
- 30% Safe Investment (6-month lock)
- 20% Home Down Payment (2-year lock)

### 📈 **Aggressive Investor**
- 20% Emergency Fund (unlocked)
- 60% High-Yield Investment (1-year lock)
- 20% Crypto Goals (3-month lock)

### 🎯 **Goal-Oriented**
- 25% Emergency Fund
- 25% Retirement Investment
- 50% Split across multiple goal buckets (vacation, car, etc.)

## ⚠️ Important Notes

- Locked funds cannot be withdrawn until unlock height is reached
- Minimum lock period is enforced by your savings rules
- Yield is calculated and distributed when claiming
- Maximum 10 buckets per user
- All percentages must sum to ≤ 100%

## 🤝 Contributing

Feel free to submit issues and enhancement requests!

## 📄 License

This project is open source and available under the MIT License.

---

**Start your automatic savings journey today! 🌟💰**
