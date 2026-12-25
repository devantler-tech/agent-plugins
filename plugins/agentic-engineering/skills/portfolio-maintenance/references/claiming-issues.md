# Claiming an issue

Use this when more than one agent picks work from the same issue list. An assignee does not stop a second
agent, and a pull request appears only after the work is done. A claim is a git ref, `agent-claim/<issue>`,
that only one agent can create.

If the consumer has a **Claim protocol** of its own, follow that instead.

Below, `claim` stands for `<installed plugin>/scripts/agent-claim.sh`. Add `--repo-dir <repository root>` to
**every** command. Without it the helper uses the repository you happen to stand in, and there `retire` can answer
"nothing to retire" while your real claim still blocks the issue.

1. **Before you start:** run `claim acquire <issue>`. It prints a commit, which is the proof that the claim is
   yours. Keep it.

   | Status | Meaning              | Do this                                                                                                                         |
   |--------|----------------------|---------------------------------------------------------------------------------------------------------------------------------|
   | 0      | The issue is yours   | Look once more for an open pull request for the issue. If there is one, retire the claim and take the next issue. If not, start |
   | 1      | Another agent has it | Take the next issue                                                                                                             |
   | 2      | Nothing is known     | Do not start. If it printed a commit, check it with `claim verify <issue> <commit>`, and treat status 0 there as status 0 here  |

   The second look matters: an agent that has just opened its pull request also retires its claim, so the issue
   can be free to claim although the work is done.
2. **While you work:** a claim is safe for two hours. Renew it before then with `claim renew <issue> <commit>`, and
   again right before you push your branch.
   The age is measured with each computer's own clock, so keep the clocks in sync: with clocks one hour apart, a claim
   is only safe for one hour.
   - **Status 0:** it prints a new commit, which replaces the one you kept.
   - **Status 1:** the claim is no longer yours, so stop.
   - **Status 2:** nothing is known. Keep the old commit, and the new one if it printed any. Run
     `claim verify` with each: the one that gives status 0 is your claim.
3. **When your pull request is open, or you give up:** run `claim retire <issue> <commit>`. The open pull request now
   shows that the issue is taken. A claim that nobody retires blocks the issue until someone takes it over.
4. **An old claim:** when no pull request is open for the issue, `claim acquire <issue> --takeover` takes a claim that is
   more than two hours old. It refuses a newer one. It also needs a repository that has had a pull request; before
   that, delete the `agent-claim/<issue>` branch by hand once you know nobody is working on it.

The helper signs each claim. Add `--unsigned` to `acquire` and `renew` when the repository does not use
signed commits.
