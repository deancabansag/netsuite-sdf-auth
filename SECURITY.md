# Security

## Reporting a problem

Please report vulnerabilities privately: open the repository's **Security** tab and choose **Report a vulnerability**. Don't open a public issue, and don't include real keys, passkeys or account IDs.

## What these scripts do with secrets

- The private key is stored unencrypted in your user folder and protected by file permissions only.
- The passkey is kept in the macOS Keychain or encrypted with Windows DPAPI.
- The CLI's `credentials_ci.p12` holds the private key. Copying it, for example to a cloud environment, gives that place the same NetSuite access as your role.

If a key may have leaked, revoke its certificate in NetSuite (Setup > Integration > OAuth 2.0 Client Credentials (M2M) Setup), then make a new one.
