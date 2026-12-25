# First-use walk

Install your own released product as a new user would. Green checks do not replace this: they use your own
setup, your own test data and one processor type.

**When:** after a release that changes installation or first use, and at least once a quarter. Note the date and
the version in your durable memory, so the next run knows when a walk is due.

1. Work where nothing you already have can change: a container, a virtual machine or a throwaway local cluster with
   its own access file. A new folder is only enough when no step installs or changes anything outside it.
2. Read the public front page and do exactly what it says. Use the published release, never your working copy.
   Look at what each command does before you run it, and follow
   [the rules for running examples](../../write-docs-introduction/SKILL.md).
3. Skip a step that would replace or remove something that was there before, use existing credentials, or send
   anything to a live service. Report it as not tried.
4. Use another processor type or operating system than CI does, if you already have one.
5. Stop at the first step that fails, needs knowledge the page does not give, or shows an empty result. Read the
   warnings too, also when the command ends well: "skipped" can mean that the product left out the very thing you
   asked for. Fix a fault where it comes from. Walk again from the beginning when the fix is published, in a later
   run if needed.
6. Add an automated check if the same fault could come back, such as a missing image platform.
7. Remove everything the walk created, and only that. Report what you did not try.

The walk gives no permission to spend money, change production or create an account. If a step needs one of
these, skip it and report it as not tried.
