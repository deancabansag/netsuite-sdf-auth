# Contributing

Issues are welcome from anyone. Pull requests can only be opened by collaborators, so if you have a change in mind, describe it in an issue first.

## Never include secrets or company details

Don't put private keys, passkeys, `.p12` files, real account IDs, certificate IDs or company names in code, docs, issues, logs or screenshots. Use placeholders such as `acme` and `1234567_SB1`.

## Making a change

- The two scripts share the same commands and options. Make the same change in both.
- Keep `netsuite-suitecloud-m2m-auth.sh` compatible with bash 3.2 and `netsuite-suitecloud-m2m-auth.ps1` with Windows PowerShell 5.1.
- Run the tests. They use a stand-in `suitecloud`, so no NetSuite account is needed.

```sh
tests/test.sh
```
```powershell
./tests/test.ps1
```

- Update `README.md` and `GUIDE.md` if behaviour changes.
- In the pull request, say what you tested, and whether it was against a real NetSuite account.
