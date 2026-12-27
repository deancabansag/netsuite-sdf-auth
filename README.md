# NetSuite SuiteCloud M2M Authorization Helper

Sets up machine-to-machine (OAuth 2.0 client credentials) authentication for the
NetSuite SuiteCloud CLI, so SDF commands run without a browser login.

- macOS: `netsuite-suitecloud-m2m-auth.sh`
- Windows: `netsuite-suitecloud-m2m-auth.ps1` (Windows PowerShell 5.1 or PowerShell 7)

Both take the same commands and options.

New to this? Follow the [step-by-step guide](GUIDE.md). Using an AI agent? Point it at [AGENTS.md](AGENTS.md).

This is an independent, community helper. It is not made or supported by Oracle or NetSuite.
It has automated tests against a stand-in CLI, but has not yet been verified against a real NetSuite account.
Try it on a sandbox first.

## Before you start

1. Install Node.js 24 LTS, JDK 17 or 21, and the CLI:
   `npm install -g --allow-scripts=@oracle/suitecloud-cli @oracle/suitecloud-cli`.
   Installing it accepts the [Oracle Free Use Terms](https://www.oracle.com/downloads/licenses/oracle-free-license.html).
   See the [installation prerequisites](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/section_1558708810.html).
2. `openssl` is needed to make keys. On macOS use OpenSSL 3 from Homebrew. On Windows,
   the one bundled with Git for Windows is found automatically.
3. In NetSuite, the account needs OAuth 2.0 enabled, and you need an administrator
   or a role with the *OAuth 2.0 Authorized Applications Management* permission.

## Use

macOS:

```sh
./netsuite-suitecloud-m2m-auth.sh check
./netsuite-suitecloud-m2m-auth.sh keygen --name sb1
# upload public.pem in NetSuite (the command prints where), copy the Certificate ID
cd /path/to/your/sdf-project
/path/to/netsuite-suitecloud-m2m-auth.sh setup --name sb1 --authid my-sb1 --account 1234567_SB1 --certificateid <id>
/path/to/netsuite-suitecloud-m2m-auth.sh run project:validate --server
```

Windows:

```powershell
powershell -ExecutionPolicy Bypass -File .\netsuite-suitecloud-m2m-auth.ps1 check
powershell -ExecutionPolicy Bypass -File .\netsuite-suitecloud-m2m-auth.ps1 keygen --name sb1
cd C:\path\to\your\sdf-project
powershell -ExecutionPolicy Bypass -File C:\tools\netsuite-suitecloud-m2m-auth.ps1 setup --name sb1 --authid my-sb1 --account 1234567_SB1 --certificateid <id>
powershell -ExecutionPolicy Bypass -File C:\tools\netsuite-suitecloud-m2m-auth.ps1 run project:validate --server
```

`setup` must run against an SDF project (the current folder, or `--project DIR`),
because the CLI requires one. It also makes the new auth ID that project's default.

## Where secrets live

| What | macOS | Windows |
| --- | --- | --- |
| Private key | `~/.netsuite-suitecloud-m2m-auth/<name>/private.pem` | `%USERPROFILE%\.netsuite-suitecloud-m2m-auth\<name>\private.pem` |
| Passkey | Keychain item `netsuite-suitecloud-m2m-auth` | `.netsuite-suitecloud-m2m-auth\passkey.dpapi` (DPAPI) |

- The private key is not encrypted. It is protected by file permissions only, so never commit or share it.
- The passkey encrypts the CLI's credentials file. If you change or lose it,
  delete `credentials_ci.p12` (in `~/.suitecloud-sdk`) and run `setup` again for each auth ID.
- On a build server, set `SUITECLOUD_CI_PASSKEY` (32 to 100 letters and digits)
  from the server's secret store. The scripts use it instead of the stored one.

## Rotating a certificate

Certificates last two years at most. Run `keygen` with a new `--name`, upload the
new `public.pem`, run `setup` again, then revoke the old certificate in NetSuite.
A sandbox refresh clears the NetSuite mapping, so create it again afterwards.

## Contributing and security

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security problems as described in [SECURITY.md](SECURITY.md).

## References

- [account:setup:ci](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/article_81134826821.html)
- [Machine-to-machine authentication](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/subsect_28104403712.html)
- [Certificate conditions](https://docs.oracle.com/en/cloud/saas/netsuite/ns-online-help/subsect_162755332391.html)

## License

[MIT](LICENSE)
