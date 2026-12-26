# Testing permissions across local builds

A local signing identity can help compare how macOS recognizes two builds of the same app. A new signing identity or an ad hoc rebuild may prompt macOS to ask for permissions again. For distribution use the [Developer ID packaging guide](RELEASES.md).

Use a disposable test account on a Mac with no installed copy of CH93 Shot. The optional `scripts/test-tcc-local.sh` experiment expects a local certificate called `CH93Shot Self-Signed`. Keep its private key local.

1. Run `scripts/test-tcc-local.sh build-v1`, open the app, and grant the permissions under test.
2. Quit the app and move the first build out of Applications. Run `scripts/test-tcc-local.sh build-v2` and compare the prompts.
3. For an ad hoc comparison, quit the app and move the second build aside, then run `scripts/test-tcc-local.sh compare`.
4. The script keeps test archives in `build/permission-tests`. Its `clean` command removes that directory.
