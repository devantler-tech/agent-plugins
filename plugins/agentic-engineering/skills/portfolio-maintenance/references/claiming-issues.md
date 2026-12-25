# Claiming an issue

Use this when more than one agent picks work from the same issue list. An assignee does not stop a second
agent, and a pull request appears only after the work is done. A claim is a git ref, `agent-claim/<issue>`,
that only one agent can create.

If the consumer has a **Claim protocol** of its own, follow that instead.

Below, `claim` stands for `<installed plugin>/scripts/agent-claim.sh`.

1. **Before you start:** run `claim acquire <issue> --repo-dir <repository root>`. It prints the commit that proves the
   claim is yours. Keep it.

   | Status | Meaning | Do this |
   |---|---|---|
   | 0 | The issue is yours | Start |
   | 1 | Another agent has it | Take the next issue |
   | 2 | Nothing is known | Do not start. If it printed a commit, check it with `verify` |

2. **While you work:** a claim is safe for two hours. Renew it before then with `claim renew <issue> <commit>`, and
   again right before you push your branch. It prints a new commit, which replaces the one you kept. On
   status 1 the claim is no longer yours, so stop.
3. **When your pull request is open, or you give up:** run `claim retire <issue> <commit>`. The open pull request now
   shows that the issue is taken. A claim that nobody retires blocks the issue until someone takes it over.
4. **An old claim:** when no pull request is open for the issue, `claim acquire <issue> --takeover` takes a claim that is
   more than two hours old. It refuses a newer one. It also needs a repository that has
   had a pull request; before that, delete the `agent-claim/<issue>` branch by hand once you know nobody is working on it.

The helper signs each claim. Add `--unsigned` to `acquire` and `renew` when the repository does not use
signed commits.
