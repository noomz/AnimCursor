# Release AnimCursor

For maintainers. You need a Developer ID Application certificate.

## Set up once

1. Build the app one time, so that Sparkle's tools are downloaded: `scripts/build-app.sh`.
2. Create the update key, or print the one you already have: `.build/artifacts/sparkle/Sparkle/bin/generate_keys`. The private key stays in your login keychain. Back it up. If you lose it, installed copies can't trust later updates signed with a new key alone.
3. Save the public key that the tool prints in `Support/sparkle-public-key.txt`, then commit the file.
4. Store your notary credentials: `xcrun notarytool store-credentials AnimCursor`. To use a profile with another name, set `NOTARY_PROFILE`.

## For each release

1. Update `VERSION` and commit.
2. Run the release script:

   ```sh
   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" scripts/release.sh
   ```

   The script builds for Apple silicon and Intel, sends the disk image to Apple for notarization, and writes `build/release/appcast.xml`. It does not publish.
3. Open the disk image and test the app.
4. Create the GitHub release `v<version>`. Attach the disk image and `appcast.xml`.

Installed copies read the appcast from the latest GitHub release.

## Update the website

The website is the `site` folder. It has no build step. To see it, run `python3 -m http.server -d site` and open `http://localhost:8000`.

The characters on the page run the app's own shader. After you change `ToyShader.swift`, run `scripts/site-shader.py` to translate it. After you change how a character looks, run `swift run animcursor-art site <folder>`, convert the pictures to WebP and put them in `site/images`. Browsers show them when they cannot run the live characters.

To publish, commit your changes and run `scripts/publish-site.sh`. GitHub Pages serves the `gh-pages` branch from its root folder.
