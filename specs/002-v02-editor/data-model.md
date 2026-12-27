# Editor data model

- **Plugin.selection** uses one unique manifest name and repository, a branch, a full pinned revision and either Core membership or one known false-by-default feature key. A selected checkout must be present and loadable.
- **Receipt.destinations** contains a config and 9 legacy or 16–28 current plugin paths with matching inventories. State moves from staged to verified to published to restored. Recheck source and profile identity before publication.
- **Syntax.revision** binds each language's parser to its upstream grammar and query revisions. Only a compatible staged set may become active.
- **Binding.command** names an absolute executable with an ordered list of literal arguments. Invalid explicit bindings halt selection. A trusted project is identified by canonical directory ancestry.
- **Progress.key** identifies a client and token. An end event retires that item without discarding other clients or tool actions.
- **Profile.features** selects 12 repositories and 4 shared modules independently. The clipboard flag and catalog IDs are separate.
