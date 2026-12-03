{ pkgs }:
let
  # Guard for shell aliases taking no arguments, so they aren't silently ignored
  noArgs = name: ''
    if [ $# -gt 0 ]; then
      echo "git ${name}: takes no arguments (got: $*)" >&2;
      return 1;
    fi;
  '';
in
{
  s = "status";
  amend = "commit --amend --no-edit";
  pushf = "push --force-with-lease";
  logo = "log --oneline";

  # Show the stack of branches that are based on the default branch
  stack = ''
    !f() {
      ${noArgs "stack"}
      DEFAULT_BRANCH=$(
        git symbolic-ref refs/remotes/origin/HEAD | \
          sed 's@^refs/remotes/origin/@@'
      );
      MERGE_BASE=$(
        git merge-base HEAD "origin/$DEFAULT_BRANCH"
      );
      git log \
        --decorate-refs=refs/heads \
        --simplify-by-decoration \
        --pretty=format:"%(decorate:prefix=,suffix=,tag=,separator=%n)" \
        "$MERGE_BASE"..HEAD;
    }; f
  '';

  # Show the base commit of the stack of branches that are based on the default branch
  stack-base = ''
    !f() {
      ${noArgs "stack-base"}
      DEFAULT_BRANCH=$(
        git symbolic-ref refs/remotes/origin/HEAD | \
          sed 's@^refs/remotes/origin/@@'
      );
      MERGE_BASE=$(
        git merge-base HEAD "origin/$DEFAULT_BRANCH";
      );
      git branch --all --points-at $MERGE_BASE;
    }; f
  '';

  # Absorb the stack of branches that are based on the default branch
  stack-absorb = ''
    !f() {
      ${noArgs "stack-absorb"}
      DEFAULT_BRANCH=$(
        git symbolic-ref refs/remotes/origin/HEAD | \
          sed 's@^refs/remotes/origin/@@'
      );
      MERGE_BASE=$(
        git merge-base HEAD "origin/$DEFAULT_BRANCH"
      );

      # Show the commits that would be absorbed
      ${pkgs.git-absorb}/bin/git-absorb \
          --dry-run \
          --force-author \
          --base $MERGE_BASE;

      # Ask for confirmation before proceeding
      read -p "Do you want to proceed? (y/N) " -n 1 -r;
      echo "";
      if [[ $REPLY =~ ^[Yy]$ ]]; then
        ${pkgs.git-absorb}/bin/git-absorb \
          --and-rebase \
          --force-author \
          --base $MERGE_BASE \
          -- --update-refs;
      else
        echo "Aborted";
      fi;
    }; f
  '';

  # Run a command on all branches that are based on the default branch
  stack-forall = ''
    !f() {
    DEFAULT_BRANCH=$(
      git symbolic-ref refs/remotes/origin/HEAD | \
        sed 's@^refs/remotes/origin/@@'
    );
    MERGE_BASE=$(
      git merge-base HEAD "origin/$DEFAULT_BRANCH"
    );
    STACK_BRANCHES=$(
      git stack | \
        ${pkgs.gawk}/bin/awk '{ lines[NR] = $0 } END { for (i = NR; i >= 1; i--) print lines[i] }'
    );
    for branch in $STACK_BRANCHES; do
      echo "Running $@ on branch $branch";
      git checkout "$branch" || return $?;
      echo "";
      eval "$*" || return $?;
      echo "";
    done;
    }; f
  '';

  # Push the stack of branches that are based on the default branch
  stack-push = ''
    !f() {
      ${noArgs "stack-push"}
      for branch in $(git stack); do
        echo "Updating branch $branch";
        git push --force-with-lease origin "$branch";
        echo ""
      done;
    }; f
  '';

  # Create a fixup by picking a commit interactively
  fixup = ''
    !f() {
      ${noArgs "fixup"}
      COMMIT_HASH=$(
        git log --pretty=format:"%h %ad %s" --date=short | \
          ${pkgs.fzf}/bin/fzf \
            --layout=reverse \
            --style=full \
            --color=dark \
            --border \
            --preview 'git show --numstat {1}' | \
          cut -d" " -f1
        );
      if [ -z "$COMMIT_HASH" ]; then
        echo "No commit selected";
        exit 1;
      fi;
      git commit --fixup=$COMMIT_HASH;
    }; f
  '';

  # Restore all branches to their remote state
  restore-remote-branches = ''
    !f() {
      ${noArgs "restore-remote-branches"}
      current=$(git rev-parse --abbrev-ref HEAD);
      git fetch --all;
      git switch --detach;
      git for-each-ref --format='%(refname:short)' refs/heads/ | \
        xargs -r git branch -D;
      git for-each-ref --format='%(refname:short)' refs/remotes/origin/ | \
        while read -r remote_branch; do \
          [ "$remote_branch" = origin/HEAD ] && continue; \
          git branch --track "''${remote_branch#origin/}" "$remote_branch"; \
        done;
      git switch "$current";
    }; f
  '';

  # Move the commits of the current branch that come after <commit> onto <target>
  reattach = ''
    !f() {
      if [ $# -ne 2 ]; then
        echo "Usage: git reattach <commit> <target-branch>" >&2;
        return 1;
      fi;
      current=$(git symbolic-ref --quiet --short HEAD);
      if [ -z "$current" ]; then
        echo "git reattach: HEAD is detached, not on a branch" >&2;
        return 1;
      fi;
      git rebase --onto "$2" "$1" "$current";
    }; f
  '';

  # Create or reset local branches to their state on a remote (default: origin),
  # without checking them out
  fetchb = ''
    !f() {
      remote=origin;
      case "$1" in
        -r|--remote)
          remote="$2";
          shift 2 || return 1;;
      esac;
      if [ -z "$remote" ] || [ $# -eq 0 ]; then
        echo "Usage: git sync-branches [-r|--remote <remote>] <branch>...";
        return 1;
      fi;
      git remote get-url "$remote" > /dev/null || return $?;
      refspecs="";
      for b in "$@"; do
        refspecs="$refspecs +refs/heads/$b:refs/remotes/$remote/$b";
      done;
      git fetch "$remote" $refspecs || return $?;
      current=$(git symbolic-ref --quiet --short HEAD);
      for b in "$@"; do
        old=$(git rev-parse --quiet --short --verify "refs/heads/$b");
        if [ "$b" = "$current" ]; then
          git reset --keep "$remote/$b" || return $?;
        else
          git branch --force --track "$b" "$remote/$b" > /dev/null || return $?;
        fi;
        echo "$b: ''${old:-(new)} -> $(git rev-parse --short "$remote/$b")";
      done;
    }; f
  '';
}
