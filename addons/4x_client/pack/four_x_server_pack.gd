class_name FourXServerPack
extends FourXPackFolder
## The content pack that the server plays by, whatever pack the game came with.
##
## Give it to [FourXClient] in place of a [FourXPackFolder]. Then [method FourXClient.sign_in] reads
## what isn't on the phone yet, and from there on the client goes by the server's pack, with its
## costs, times and rewards. It is kept on the phone, so the next start has it at once, also without
## a connection.
##
## When the server gets another one while the player is in, [signal FourXClient.pack_changed] tells
## once the client goes by it.
##
## The pack in [param folder] is for the time before that: for the first start, and for as long as
## the server's can't be read. When it can't be read itself, the log has an error, also while the
## server's is used. A game never gets a mix of the two.
## [codeblock]
## var pack := FourXServerPack.new("res://content")
## var client := FourXClient.new(FourXHttpConnection.new("https://play.example.com"), pack)
## [/codeblock]

const PackFiles := preload("pack_files.gd")
const PackMemory := preload("pack_memory.gd")

const KEPT_FOLDER := "user://4x_client/packs"

var _kept_folder: String


## [param folder] is the pack that the game came with. [param kept_folder] is for tests.
func _init(folder: String, kept_folder: String = KEPT_FOLDER) -> void:
	super(folder)
	_kept_folder = kept_folder


## Every server has a pack of its own there. That of a server that forgets everybody after a restart
## isn't kept longer than that.
func find_store(address: String) -> PackStore:
	if not address:
		return PackMemory.new()
	return PackFiles.new(_kept_folder, address)
