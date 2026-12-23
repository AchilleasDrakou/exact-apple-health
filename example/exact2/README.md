# Exact 2 example

A small Exact 2 app that uses `exact-apple-health` by relative path.

- **Today**: one health day. A row says `No data` (nothing visible to the app), a number (`0` is a recorded zero) or `Not available` (the read failed, with the reason).
- **Checks**: writes known samples to the real Health store, reads them back, compares and deletes them. See [E2E.md](E2E.md).

The samples are synthetic and dated 2019. Use a simulator or a test phone with no health data in 2019.

## Run

You need a Mac with Xcode, Bun and a checkout of [Exact](https://github.com/expo/exact), branch `exact2-release`, anywhere on disk.

```sh
export EXACT=/path/to/your/exact      # your checkout
cd example/exact2
bun install
bun "$EXACT/scripts/exact.mjs" setup --check --platform ios
bun "$EXACT/scripts/exact.mjs" new . --update   # writes exact.mjs for your checkout (ignored by git)
bun exact.mjs ios --run --sim "<simulator name or udid>"
```

Run `bun install` again after an edit to the package: a build reads the installed copy. The package here is a parent of the app, so the install copies the repository, this folder included. If that is slow or fails, pack it (`bun pm pack` at the repository root) and point the dependency at the tarball, without committing that change.

## Phone

`bun exact.mjs ios --device` needs a development profile for `dev.example.exactapplehealth` with HealthKit on. To use an id you own, change it in `app.json`, `appId` in `app.ts` and `APP_ID` in `checks.ts`.
