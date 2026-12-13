# Bellwater 1 account pilot

The normal server and Windows package run a local, password-free test
village. Never enter a password there. Only the Go integration harness
starts the account handler, on an ephemeral encrypted loopback socket.
It uses generated test inputs, a temporary test certificate and a separate
temporary database. The [account screen](screenshots/bellwater-login.png)
is a QA preview. There is no sign-in service for players.

## What the client can ask

1. Send `{"type":"availability"}` within five seconds of opening a socket.
   The reply has type `availability`, a `mode`, `auth_available` and
   `worlds` containing just `{"id":"bellwater_1","name":"Bellwater 1"}`.
   One probe is allowed. Send the next message within 90 seconds or reconnect.
2. In `local` mode, `auth_available` is false. Offer development names
   only. A direct `hello` with `name` still works without a probe.
3. Account clients must verify the expected WSS endpoint and
   certificate before requesting any credentials. Require `mode` equal to
   `account` **and** `auth_available` true. A server message cannot establish
   trust. Fail closed on an invalid certificate, unexpected host or mode.
4. The account harness requires the probe followed by a text frame with
   exactly `type` (`login` or `register`), `world` (`bellwater_1`),
   `username` and `password`. Usernames start with an ASCII letter and
   contain up to 16 ASCII letters, digits or underscores. They are
   case-insensitive. Passwords preserve spaces and case and accept 15–128
   Unicode characters. Never put passwords in URLs, command arguments,
   screenshots, local saves or logs. Require manual entry on every launch.
5. The first `state` confirms entry. A rejected request gives one generic
   `auth` error and closes the connection. A character can have one active
   connection. Later game commands cannot select a different character.

## Server boundaries

The pilot rejects plaintext before the WebSocket upgrade. The service
uses a different bbolt bucket layout from development worlds. Both modes
refuse the other's database. There is no import of unverified local names.
One transaction creates the verifier and fresh character. A read validates
the identity set against existing characters before the world can open.
Gameplay saves contain no credential material.

The first verifier format stores a version byte, a 16-byte random salt
and a 32-byte Argon2id digest. The server fixes the cost at 32 MiB, two
passes and one lane, and compares digests in constant time. Hashing runs
outside the simulation lock. The single-source pilot allows two concurrent
hashes and 12 attempts per minute across connections. This limit needs
a different design for multiple networks or shared hosts.

The [OWASP storage guide](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html)
and [Go Argon2 package](https://pkg.go.dev/golang.org/x/crypto/argon2)
inform the verifier design. The [authentication guide](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html)
and [WebSocket guidance](https://cheatsheetseries.owasp.org/cheatsheets/WebSocket_Security_Cheat_Sheet.html)
cover error handling, request limits and transport.

## Godot on encrypted loopback

The [Go harness](../server/account_client_test.go) creates a new root
and server certificate in memory for each run. The server binds to an
ephemeral port on 127.0.0.1. It accepts only the account protocol.
The test gives the editor process the public root in a temporary file
and the URL via `BELLWATER_QA_CA` and `BELLWATER_QA_WSS`. No key is
installed or exported. The test checks the certificate for that IP
before it asks about the world. See the
[Go certificate API](https://pkg.go.dev/crypto/x509#CreateCertificate)
and [Godot TLS options](https://docs.godotengine.org/en/stable/classes/class_tlsoptions.html).

The first [probe](../tools/tests/tls_probe.gd) checks availability only.
The [scene test](../tools/tests/account_loop.gd) waits for verification,
captures an empty selector if requested, and generates a temporary
test password. It registers a fresh character, earns a log and 10 XP,
opens a new scene, verifies a wrong password cannot enter, then signs
in manually and checks the log and XP. The harness withholds arbitrary
account client output. Use only generated data.

```powershell
$env:GODOT_BIN = (Get-Command godot).Source
$env:BELLWATER_ACCOUNT_QA = '1'
go test ./server -run '^TestAccountClientHarness$' -count=1 -v -timeout 5m
Remove-Item Env:BELLWATER_ACCOUNT_QA
```

To render the empty selector, set `BELLWATER_CAPTURE` to an unused
absolute PNG filename before the run. The result uses `-login.png`.
The ordinary game has no password prompt. No private data is required.

## Verification and remaining work

Run `go test ./server -run Account -count=1`. The tests use real WSS
connections and check registration, exclusive sign-in, failure responses,
fresh characters, a completed quest, replay rejection, restart, separate
salts, failed saves, corrupt identities and refusal across modes.

The offline restore test closes the database, uses the
[copy routine](../server/copy.go) to write a backup in a temporary
directory and opens a separate copy. It verifies that the ordinary
`-copy-save` command cannot copy an account world. Both accounts must
authenticate again. It checks inventory, XP, position, a completed
story, rejection of a second claim, and byte equality of the untouched
original and backup. This tests restoration of the whole database.
Backups contain account verifiers. Keep them private and outside Git.

The public client, certificate provisioning and renewal, multi-source
abuse controls, account recovery, operational backups, security review and a
separate-PC test are outstanding. There is no public listener or deployment.
