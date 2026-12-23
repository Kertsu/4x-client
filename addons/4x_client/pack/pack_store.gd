@abstract
extends RefCounted
## Where the pack of one server is kept. A file is known by its key there, never by its path.

const PackManifest := preload("pack_manifest.gd")

## What the pack that was kept last consists of. Null when there is none or it can't be read.
@abstract func find_manifest() -> PackManifest

## A file as it was kept. Empty when it isn't there or was damaged since.
@abstract func find_file(key: String) -> PackedByteArray

## Keeps a file beside those of the pack that is there. False when that doesn't work.
@abstract func keep_file(key: String, bytes: PackedByteArray) -> bool

## Makes this the pack that is kept, all at once, and drops every file it doesn't name. Its own have
## to be here by now. False when that doesn't work, and then the one before it stays.
@abstract func keep_manifest(manifest: PackManifest) -> bool
