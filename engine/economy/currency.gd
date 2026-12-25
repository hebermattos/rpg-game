extends RefCounted
## Largest nonnegative balance exactly representable by JSON interoperable numbers.
const MAX_BALANCE := 9007199254740991

static func can_credit(balance: int, amount: int) -> bool:
	return balance >= 0 and balance <= MAX_BALANCE and amount >= 0 and amount <= MAX_BALANCE - balance

## Rewards may be capped instead of invalidating a save or overflowing.
static func reward_amount(balance: int, amount: int) -> int:
	if balance < 0 or balance > MAX_BALANCE or amount <= 0:
		return 0
	return mini(amount, MAX_BALANCE - balance)
