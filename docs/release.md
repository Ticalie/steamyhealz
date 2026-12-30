# Releasing

## Once

1. Create the project on https://authors.curseforge.com: World of Warcraft, name Steamy Healz, license MIT, avatar `docs/brand/logo-400.png`. The README's text works as the description.
2. Put its project ID in `SteamyHealz.toc`: `## X-Curse-Project-ID: 123456`.
3. Make an API token at https://authors-old.curseforge.com/account/api-tokens and save it in the `release` environment: `gh secret set CF_API_KEY --env release`. Never put it in a file.

## Every version

1. Raise `## Version:` in `SteamyHealz.toc` and write what changed in `CHANGELOG.md`.
2. Run `sh tests/run.sh`, try it in a real dungeon, commit and push.
3. Tag it: `v0.12.0-beta` for a beta, `v1.0.0` for a normal release. Push the tag, then approve the release on its GitHub Actions run; `.github/workflows/addon.yml` does the rest. A pushed version tag can't be deleted or force-moved.

Without a tag, each push leaves the zip as an artifact on its GitHub Actions run.
