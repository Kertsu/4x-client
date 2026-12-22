@abstract
extends RefCounted
## What one answer of the server says about the subject of a part. A newer answer makes a new one.

const NEVER_MS := 9_223_372_036_854_775_807

## From this moment on it may not be true any more, by the server's clock in Unix milliseconds.
var old_from_ms := NEVER_MS
