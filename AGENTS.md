# Agent instructions

## Checks

Run these before any review. They mirror `.github/workflows/ci.yml`.

Always run the Markdown lint, the `markdown` job in CI:

```sh
npx --yes markdownlint-cli2@0.24.2 "**/*.md" "#**/node_modules" "#.claude/**"
```

The `#.claude/**` ignore keeps local agent files, which are untracked and
which CI never sees, out of the lint. The version matches the one the pinned
`markdownlint-cli2-action` bundles: bump it when that action is bumped.

When the change touches any file other than `.md` files, `LICENSE` or
`NOTICE`, also build the image, as the `build` job does:

```sh
docker build --platform linux/amd64 .
```

CI skips the build for a pull request that changes only those files, so the
build is not needed locally then either.

The vulnerability scan and the smoke tests stay in CI. They run on the built
image in the `build` job and are not part of the local checks.

Both commands run non-interactively and change no files. `git add` new files
before you run them.
