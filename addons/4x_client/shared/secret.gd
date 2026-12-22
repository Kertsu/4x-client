extends RefCounted
## Secrets that nobody can guess, in the form the engine wants them.

const BYTES := 32


## 32 random bytes as base64url without padding: 43 letters, digits, `-` and `_`.
static func random() -> String:
	var base64 := Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(BYTES))
	return base64.replace("+", "-").replace("/", "_").trim_suffix("=")
