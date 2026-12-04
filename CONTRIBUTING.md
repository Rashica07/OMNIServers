# Contributing to OMNIServers

Thanks for wanting to help! OMNIServers is a free, open source Minecraft server manager, and it gets better when people try it, report what broke and send fixes.

## Ways to help

- **Try it and report bugs.** Use the [bug report form](https://github.com/Rashica07/OMNIServers/issues/new?template=bug_report.yml).
- **Suggest a feature.** Use the [feature request form](https://github.com/Rashica07/OMNIServers/issues/new?template=feature_request.yml), or talk it through first in [Discussions](https://github.com/Rashica07/OMNIServers/discussions) or on [Discord](https://discord.gg/SQwCjE38Jt).
- **Test the Linux and Android builds.** They have had the least testing. Tell us your distro, desktop and what happened.
- **Send a pull request.** Fixes, docs, translations and tests are all welcome.
- **Improve the website.** It is plain HTML in [`site`](site).

## Before you start

1. Read [SKILLS.md](SKILLS.md). It explains where everything lives, how to build and test, and the rules that keep the Mac and Desktop apps in step.
2. For anything bigger than a small fix, open an issue or start a discussion first so nobody builds the same thing twice.
3. Please do **not** rename identifiers, bundle ids, namespaces or the Sparkle feed in a drive-by change. Names like `craftpanel` are the project's old name and renaming them affects updates, saved data and signing.

## Sending a pull request

1. Fork the repo and create a branch from `main`.
2. Make your change, and keep it focused on one thing.
3. Build and run the tests for the app you touched (commands are in [SKILLS.md](SKILLS.md)).
4. If you change behaviour in the Mac app or the Desktop app, check whether the other one needs the same change.
5. Open the pull request and fill in the template.

By contributing you agree that your work is released under the [GPL-3.0](LICENSE), the same licence as the project.

## Conduct

Be kind and assume good faith. See the [Code of Conduct](CODE_OF_CONDUCT.md).

## Security

Please do not report security problems in a public issue. See [SECURITY.md](SECURITY.md).
