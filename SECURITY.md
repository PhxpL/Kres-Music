# Security

## Report a problem

Please do not open a public issue for a security problem. On GitHub, open the **Security** tab of this repository and choose **Report a vulnerability**. Only the maintainers can read what you write.

Helpful to include: the KresMusic version (**Settings › General**), your macOS version, the steps to reproduce, and what someone could do with the problem. Never include cookies, passwords or tokens.

KresMusic is a small project run in spare time. Reports are read as soon as possible, and you will be told when a fix is released.

## Supported versions

Only the [latest release](https://github.com/PhxpL/Kres-Music/releases/latest) gets fixes.

## What matters most

- Anything that could leak a signed-in session. It is stored in files only your user account can read, under `~/Library/Application Support/KresMusic/`.
- Anything that lets a device control the Web Remote without being paired.
- Traffic that goes around the proxy set in Settings.
