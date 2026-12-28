# Security

## Reporting a problem

Please don't open a public issue. Use "Report a vulnerability" on the Security tab of this repository. You should get an answer within a week. Fixes go into the newest release only.

Please never send a real transcript or a real key. A made-up transcript that shows the problem is enough.

## What Marrow does with your data

Marrow reads the transcripts of your coding agents. They hold what you typed, what the agents wrote, the commands they ran and parts of your files, so they can also hold passwords and private text.

- It makes no network connections, and it runs no other programs.
- What a search prints goes to the agent that ran it, and so to the company whose model that agent uses, like everything else the agent reads.
- It never changes or deletes a transcript.
- Its index is in `~/.marrow`. On a Mac and on Linux, Marrow lets only your user account into that folder. On Windows it sets no rights of its own: the folder gets those of your user folder, which other accounts can't open, except administrators and the system. If you put the index somewhere else with `MARROW_HOME`, check who can read it there. Marrow doesn't encrypt the index. On Windows, you can [encrypt the index and the transcripts](docs/guide.md#encrypt-the-index-on-windows). To remove everything Marrow has stored, delete that folder.
- By default Marrow keeps the text when you or an agent delete a transcript. `marrow forget ID --yes` removes a session and keeps it out. You can [turn on automatic removal](docs/guide.md#remove-deleted-transcripts) for files that disappear. This includes automatic expiry. A restored file can come back. Marrow keeps text when it can't confirm a deletion.
- Removing text from the index does not securely wipe the disk. A running search may still see it. Backups, snapshots and older indexes set aside during an upgrade can hold it too.
- Project folders in `~/.marrow/exclude` stay out of search. With `~/.marrow/include`, only the folders in it are read. With `~/.marrow/codex-subagents-by-folder`, what a Codex subagent wrote itself can come in although its parent session is left out, and it can repeat what it was told. Existing texts stay on disk until you confirm `marrow forget --excluded --yes`. The folder cache may still hold file names. Another session can quote one you left out. Anyone who can read your files can still read those transcripts or change the list.
- Before it stores text, Marrow replaces likely keys and passwords with `[secret]`. It looks for private keys, service keys and credentials in settings, commands, password files, addresses, headers, cookies and signed links. It also checks some forms, notes and login calls. An unfamiliar key is easier to spot if it has a short prefix and a long mix of letters and digits. It can miss a secret, especially in prose or incomplete output. It can also hide ordinary text. Treat the index as you treat the transcripts.
- The upgrade from 0.1.5 also checks text copied from the old index when the transcript is gone. A backup or an older index left aside after a problem can still hold the original text. If a key was exposed, revoke it.
- `marrow raw` prints the original line of a transcript, with nothing masked.

Transcripts can hold text from web pages and files that other people wrote. An agent that searches with Marrow reads that text again. The skill tells it to treat results as a record and not as instructions, but a model may not always follow that.

## What counts as a problem

These do: a transcript that makes Marrow crash, run something, write anywhere but in its own folder (or, for `marrow setup`, in the agents' folders for skills) or send control codes to your terminal; an index that other users can read; a common kind of key that is not masked.
