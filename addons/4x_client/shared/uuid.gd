extends RefCounted
## Random ids in the form the engine wants for keys.

const BYTES := 16


## A random UUID, version 4.
static func random() -> String:
	var bytes := Crypto.new().generate_random_bytes(BYTES)
	# The bits that say "version 4" and "variant 1".
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80

	var hex := bytes.hex_encode()
	return "-".join(
		[hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20)]
	)
