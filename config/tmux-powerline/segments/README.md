# Custom tmux-powerline Segments

## git_repo.sh

Displays the current pane's Git repository name for repositories under `~/.ghq/` and supported worktree paths.

### Features
- Shows the active pane's repository name for repos under `~/.ghq/` and supported worktrees
- GitHub repositories display with  icon (nf-cod-github)
- Format: `owner/repo` for GitHub repos under `~/.ghq/github.com/`
- Format: `worktree-icon + owner/repo` for `${WORKTREE_BASE_DIR}/github.com/...`

### Configuration
```bash
# Repository symbol (GitHub repos will show nf-cod-github automatically)
# export TMUX_POWERLINE_SEG_GIT_REPO_SYMBOL=""
```

## tmux_window_name.sh

Displays the current tmux window's detailed repository label when explicitly added to a theme.

### Features
- Reads `@tmux_window_full_name`, which is maintained by `tmux-git-window-name`
- Falls back to `#W` when no detailed label is available
- Format: `owner/repo` for GitHub repos under `~/.ghq/github.com/`
- Window list still uses the shorter `repo` label

### Configuration
```bash
# Max window name length
TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_MAX_LEN="60"
# Window name truncate symbol
TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_TRUNCATE_SYMBOL="…"
```

## git_branch_status.sh

Displays the current Git branch name and commit status.

### Features
- Shows current branch name with  icon (nf-pl-branch)
- Commit status displayed at the end of branch name:
  -  (nf-fa-ok_sign) for clean repository
  -  (nf-fa-remove_sign) for uncommitted changes
- Branch name truncation for long names

### Configuration
```bash
# Max branch name length
TMUX_POWERLINE_SEG_GIT_BRANCH_MAX_LEN="24"
# Branch truncate symbol
TMUX_POWERLINE_SEG_GIT_BRANCH_TRUNCATE_SYMBOL="…"
```

### Usage

Add the active-pane repository and branch segments to your tmux-powerline theme configuration:

```bash
TMUX_POWERLINE_RIGHT_STATUS_SEGMENTS=(
    # ... other segments ...
    "git_repo 33 235"           # Blue text on dark background
    "git_branch_status 64 235"  # Green text on dark background
    # ... other segments ...
)
```

### Example Output

- ` dotfiles  main ` - Clean GitHub repository on main branch
- ` dotfiles  main ` - Supported worktree repository on main branch
- ` project  feature/new-feature ` - GitHub repository with uncommitted changes
- ` main ` - Repository outside ~/.ghq/ showing only branch and clean status
- ` :a1b2c3d ` - Detached HEAD state with uncommitted changes
