# Source Control

- Use the native VCS of the repository for workflows that change the repository.
- A Jujutsu repository has a `.jj` directory. This includes colocated repositories that also have `.git`.
- In a Jujutsu repository, use `jj` to change history or the working copy. Use raw Git only to read and inspect.
- In a Jujutsu repository, do not use raw `git add`, `git stage`, `git history`, or `git commit`.
- In a Git-only repository, use Git normally.
- Write short, clear commit messages in the Conventional Commits format.
- Write commit subjects in the imperative mood and present tense.
- Start each subject with a type prefix such as `feat:`, `fix:`, `docs:`, `chore:`, `refactor:`, or `test:`. A scope is optional.
