# Agent instructions

## Tooling

`.tooling/tools.txt` lists the tools that this repository needs. Run `.tooling/check.sh --check` before the first command in a new checkout or on a new machine, and when a command is not found. If a required tool is missing, show the user the install command from the output and ask before you run `.tooling/check.sh --install <tool>`. When a change adds, drops or upgrades a tool, update `tools.txt` in the same change.
