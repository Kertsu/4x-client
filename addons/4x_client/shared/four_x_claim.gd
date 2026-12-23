class_name FourXClaim
extends FourXResult
## How an order went that gives the player a reward.

## What the base really got. Resources stop at the storage limit, and first pay what the base owes
## after a refunded purchase. So it can be less than what was promised, down to 0. Empty when the
## claim was refused.
var reward := FourXReward.new()
## The points for [member FourXClient.vip] that came with it. Only the daily reward gives some.
var vip_points := 0
