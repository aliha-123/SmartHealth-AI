# Put SmartHealth AI on Aliha's GitHub (aliha-123)

The project in this folder is already a Git repository (branch `main`, first commit by Aliha Iqbal). It only needs to be pushed to GitHub. No password or token is ever written into these files.

## Way 1 - GitHub Desktop (easiest)
1. Install **GitHub Desktop** (desktop.github.com) and sign in as **aliha-123**.
2. **File > Add local repository** and choose this `SmartHealth-AI` folder.
3. Click **Publish repository**. Name: `SmartHealth-AI`. Untick "Keep this code private" if you want the free web demo (GitHub Pages needs a public repo on the free plan).

## Way 2 - Command line
1. On github.com (signed in as aliha-123): **New repository** > name `SmartHealth-AI` > **leave it empty** (no README, no .gitignore) > Create.
2. In a terminal inside this folder:
```bash
git remote add origin https://github.com/aliha-123/SmartHealth-AI.git
git push -u origin main
```
Git opens a browser window to sign in. Sign in there, never in a chat.

## After the push
1. **Settings > Pages > Source: GitHub Actions** (turns on the web demo).
2. Open the **Actions** tab. The "Build SmartHealth AI" run starts by itself (about 15-25 minutes).
3. When it is green, open the run and download:
   * **SmartHealth-AI-android** - the APK to install on any Android phone (allow "install unknown apps").
   * **SmartHealth-AI-ios-unsigned** - the iPhone build. Installing on a real iPhone needs a Mac with Xcode and an Apple ID (free for your own phone for 7 days, or the $99/year Apple Developer Program for TestFlight / App Store).
   * The web demo link appears in the run summary: `https://aliha-123.github.io/SmartHealth-AI/`.

## If a run turns red
Open the red step, copy the error lines and paste them into the Claude chat. They will be fixed and you push the update the same way (GitHub Desktop: **Fetch / Pull**, then commit and **Push**).
