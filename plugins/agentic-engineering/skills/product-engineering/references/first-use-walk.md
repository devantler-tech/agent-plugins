# First-use walk

Install the released product as a new user would. Green checks do not replace this: they use your own
setup, your own test data and one processor type.

**When:** after a release that changes installation or first use, and at least once a quarter.

1. Read the public front page and do exactly what it says, in a new folder or a throwaway local cluster with
   its own access file. Use the published release, never your working copy. For a third-party product, or a
   command you cannot judge as safe, stop and report instead.
2. Use another processor type or operating system than CI does, if you already have one.
3. Stop at the first step that fails, needs knowledge the page does not give, or shows an empty result. Fix it
   where it comes from, then start again from the beginning.
4. Add an automated check if the same fault could come back, such as a missing image platform.
5. Remove everything the walk created, and only that. Report what you did not try.

The walk gives no permission to spend money, change production or create an account. If a step needs one of
these, skip it and report it as not tried.
