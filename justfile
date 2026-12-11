set shell := ["bash", "-euo", "pipefail", "-c"]

# List available recipes
default:
    @just --list

# Regenerate the dtools script from src/ using Bashly (requires Docker)
build:
    @./scripts/build.sh
    @printf "\n\nRun 'source ~/.bashrc' to re-evaluate the completions\n"

# Build, then install the latest released dtools and its completions
install: build
    @./scripts/install.sh
    @printf "\n\nRun 'source ~/.bashrc' to complete the install\n"

# Print the version declared in src/dtools.yml and in the generated dtools script
version:
    @echo "src/dtools.yml: $(sed -n 's/^version: *//p' src/dtools.yml)"
    @echo "dtools:         $(sed -n 's/^[[:space:]]*declare -g version="\(.*\)"$/\1/p' dtools)"

# Tag the current main commit as v<version> and push the tag to trigger the release workflow
release version:
    #!/usr/bin/env bash
    set -euo pipefail

    version="{{ version }}"
    version="${version#v}"
    tag="v${version}"

    if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+.*$ ]]; then
      echo "error: '$version' is not a valid version (expected X.Y.Z or X.Y.Z-suffix)" >&2
      exit 1
    fi

    branch="$(git branch --show-current)"
    if [[ "$branch" != "main" ]]; then
      echo "error: releases must be tagged from main (currently on '$branch')" >&2
      exit 1
    fi

    if [[ -n "$(git status --porcelain)" ]]; then
      echo "error: working tree is not clean; commit or stash your changes first" >&2
      exit 1
    fi

    git fetch --quiet --tags origin main
    if [[ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]]; then
      echo "error: local main is not in sync with origin/main; pull or push first" >&2
      exit 1
    fi

    if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
      echo "error: tag $tag already exists" >&2
      exit 1
    fi

    yml_version="$(sed -n 's/^version: *//p' src/dtools.yml)"
    bin_version="$(sed -n 's/^[[:space:]]*declare -g version="\(.*\)"$/\1/p' dtools)"
    if [[ "$yml_version" != "$version" || "$bin_version" != "$version" ]]; then
      echo "error: version mismatch for $tag" >&2
      echo "  src/dtools.yml: ${yml_version:-<missing>}" >&2
      echo "  dtools:         ${bin_version:-<missing>}" >&2
      echo "Update 'version:' in src/dtools.yml, run 'just build', and commit before releasing." >&2
      exit 1
    fi

    git tag -a "$tag" -m "Release $tag"
    git push origin "$tag"
    echo "Pushed $tag; the 'Create release' workflow will publish it."
