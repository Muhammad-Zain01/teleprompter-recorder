# Working on this project

Instructions for anyone who changes this project, including AI assistants. **Read these two files before you do anything:**

1. **[docs/SPEC.md](docs/SPEC.md)** says **what** we are building and why: the end goal, the promises we never break, and what is out of scope.
2. **[docs/PROCESS.md](docs/PROCESS.md)** says **how** we work: code standards, DRY, errors that must never be there, the review list and the commit rules.

If a request goes against one of them, say so and ask before you continue. If this file and those two disagree, those two win.

## The steps for every task

1. **Read** the spec and the process. Check that the task fits the goal.
2. **Look** for code that already does it. The code layout is in [docs/development.md](docs/development.md).
3. **Change** one thing at a time, and add its test.
4. **Check.** Run this before every commit and every review, and fix everything it reports:

   ```bash
   sh scripts/check.sh
   ```

5. **Review** your change against the [review list](docs/PROCESS.md#review-list).
6. **Update the docs** if they are no longer true.
7. **Report** what you changed, what you tested and what you did not test.

## Never

- **Never credit Claude or any other AI tool** in commits, pull requests or release notes. No `Co-Authored-By` line and no "Generated with" line.
- **Never commit or push** unless the owner asks for it.
- **Never delete or replace someone's recording** without them asking, and never skip the Trash.
- **Never skip or weaken a check** to get a change through.
- **Never say something works** if you only saw it build, or only tried it with the simulated camera.

## Where to find things

| You need | Look in |
|---|---|
| The goal, the promises and what comes next | [docs/SPEC.md](docs/SPEC.md) |
| Code standards, checks and commit rules | [docs/PROCESS.md](docs/PROCESS.md) |
| Feature IDs, file safety rules and known limits | [docs/reference.md](docs/reference.md) |
| Code layout, single tests and signing | [docs/development.md](docs/development.md) |
| Tests that need a real camera | [docs/testing.md](docs/testing.md) |
| How to use the app | [README.md](README.md) |
