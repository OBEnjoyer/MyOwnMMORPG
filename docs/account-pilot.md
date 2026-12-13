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

## Saved recovery codes

Only [automated tests](../server/recovery_test.go) use these two
requests. They require the same verified WSS socket, first availability
probe and exact world as sign-in. The character must be offline. There
is no recovery UI and no email service. The pilot uses generated inputs.

| Request type | Required fields besides `type` | Action |
| --- | --- | --- |
| `issue_recovery` | `world`, `username`, `password` | Recheck the current password and replace any prior code |
| `recover` | `world`, `username`, `code`, `new_password` | Consume one code and replace both the password verifier and code |

On success the sole response has `type` equal to `recovery` and a
new `code`. The socket closes. Login still requires a separate manual
action. A rejected operation returns the usual generic error.
The new password follows the normal length limits and must differ
from both the code and the old password. Both operations share the
sign-in attempt budget and worker limit.

The [server](../server/recovery.go) generates 160 random bits and sends
32 Base32 characters once. It stores only a SHA-256 digest bound to the
canonical account name. A reset uses a fresh salt and the same Argon2id
parameters as registration. The transaction rechecks the code before
replacing it. Login and reset cannot race between verification and world
entry. Gameplay continues during password hashing.

If the reply is lost after commit, the new password is already active.
A test can request another code with that password. A raw copy of an older
account backup can restore an older verifier and a previously used code.
Before real use we need a separately protected checkpoint service,
recovery notifications, secure offline handling and a reviewed enrollment
flow. No player should provide account data in this build.

The pilot draws on the [NIST guidance on saved recovery codes](https://pages.nist.gov/800-63-4/sp800-63b.html)
and the [OWASP password reset guidance](https://cheatsheetseries.owasp.org/cheatsheets/Forgot_Password_Cheat_Sheet.html).
It does not implement a complete identity service.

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
in manually and checks the log and XP. After both registration and login,
it requires at least three compact motion updates and no fallback.
The harness withholds arbitrary
account client output. Use only generated data.

```powershell
$env:GODOT_BIN = (Get-Command godot).Source
$env:BELLWATER_ACCOUNT_QA = '1'
go test ./server -run '^TestAccountClientHarness$' -count=1 -v -timeout 5m
Remove-Item Env:BELLWATER_ACCOUNT_QA
```

To render the empty selector, set `BELLWATER_CAPTURE` to an unused
absolute PNG filename before the run. The result uses `-login.png`.

### Four separate launches

The same command first runs four headless Godot processes on one PC.
Each starts with a fresh WSS server, temporary certificate and empty
sign-in fields. The test clicks a choice before entering generated data.
A private input pipe keeps those values out of the process arguments.
The harness checks output, settings, logs and profile files for the
generated strings. The four launches do not take screenshots.

| Launch | Profile | Expected result |
| --- | --- | --- |
| Register Fern | First | Finish the first story. Walk to (14,8). |
| Sign in as Fern | First | Restore the log, ore, XP and position. Reject a second quest claim. |
| Register Pip | First | Start at (10,8) with no items or XP and the first story available. |
| Sign in as Fern | Second | Restore Fern’s progress from the server and reject replay again. |

The server closes its database between runs. The fourth process has
a different settings directory on the same machine.

### Two signed-in players

Next, Fern and Pip launch together in separate Godot processes with
separate profiles. Both use the same new loopback WSS server. Each
client waits for the other player's movement before continuing.

1. Fern adds Pip to her friends and crosses the bridge to (16,8).
   Only Fern should see Pip on her friend list.
2. Pip gathers a log and walks to (12,8). Fern sees Pip arrive and
   takes one more step east. Pip checks that Fern has no friend tint.
3. Pip exits. Fern sees Pip leave and exits too. The test restarts
   the village for each account and swaps their client profiles.

| Return | Position | Expected private state |
| --- | --- | --- |
| Fern | (17,8) | Pip on her list, one log and one ore, 20 Woodcutting, 20 Mining and 10 Crafting XP. First story complete. |
| Pip | (12,8) | Empty friend list, one log and 10 Woodcutting XP. First story still available. |

These four additional launches also check for leaked generated input
and leave captures disabled. A remote machine,
certificate renewal in service and a packaged account client still
need separate verification.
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

The [recovery drill](../server/recovery_test.go) also takes a copy
before rotating the password and code. It records the SHA-256 digest
of the latest trusted, stopped village separately in memory. The copy
routine checks the entire stream against that digest before publishing
the destination. The older copy fails even though its internal records
are valid. Restoring the current bytes preserves the new login and the
completed quest. The old password and spent code still fail.

This works only with an independently trusted current digest. Taking
a checksum of the candidate backup itself cannot establish freshness.
Opening an old file directly bypasses the copy routine.

### Reopening the checkpoint index

The [second drill](../server/checkpoint_test.go) opens and closes two
bbolt databases in separate temporary directories. One holds the live
village and its account records. The other holds one SHA-256 digest for
Bellwater 1. Backups go into a third directory.

1. Start a fresh test world with a new, exclusively created index.
   Register a generated account, earn a log and issue a recovery code.
2. Stop the world. Copy its database to a fresh filename, verify the
   bytes against the stopped world and store the digest in the index.
3. Reopen the index. Copy the backup to a fresh working file only if
   its contents match. Remove the old digest in the transaction before
   letting the test start a writable world.
4. Reset the account over WSS. Stop the world and record the next
   backup. Reopen the index and try both backups. Only the latest
   succeeds. Verify the original XP and inventory with the new login.
   The earlier password and spent code must fail.

After an interrupted run the index has no usable digest. The test
refuses to start from the previous backup. It also checks a missing
index, a second concurrent opener, a mismatched world, malformed digests
and an occupied backup path. Run `go test ./server -run AccountCheckpoint`.

All data here lives on the same test machine. The harness assumes the
index and the live file are trusted. Rolling back both the index and
the backup defeats this check. A real service needs independent
protection for the index and a procedure to reconcile interrupted
sessions. The test adds no command to the game or release server.

### The village process exits mid-harvest

Run `go test ./server -run '^TestAccountCheckpointWorkerExit$' -count=1`.
The [parent test](../server/interruption_test.go) keeps exclusive access
to the index. It starts a copy of the test executable in a private
directory with the working database. Generated inputs travel through
standard input. The child resets the account over encrypted loopback,
logs in, finishes the first story and starts chopping willow. After
two ticks of work it exits with the socket and database still open.

The parent waits for that specific exit, then checks the database
pages, accounts and saved world before recording a new backup. On
restart, the old backup, password and recovery code must all fail.
The new login must show the completed story, its items and XP, an
available willow and no pending work. A second quest claim fails.
Cutting the willow from the start awards one log and 25 XP.

This covers a worker exit after committed writes on one PC. The
parent and private working directory must survive. Loss of the index,
power failure and interruption during a disk write remain untested.

### Exiting before commit

Run `go test ./server -run '^TestAccountCheckpointBeforeCommit$' -count=1`.
Each case starts with a generated account, one recovery code and both
objectives of **A Frame for the Bell** complete. Fern has yet to claim
the reward. The child opens the private working copy directly and
reads back one of two changes inside a bbolt write transaction.

| Change staged in the child | What the parent verifies after restart |
| --- | --- |
| Replace the verifier and rotate the recovery code | The original login still works. The proposed password fails. The original code can reset the password once. |
| Mark the story complete and award XP | Fern still has the log, ore and progress. The first successful claim raises the three skills to 20, 20 and 10 XP. A second claim fails. |

The child exits before the transaction can commit. The parent validates
the same file and tests the retries over encrypted loopback. The drill
does not interrupt a disk write or simulate machine loss.

The public client, certificate provisioning and renewal, multi-source
abuse controls, player-facing recovery, operational backups, security review and a
separate-PC test are outstanding. There is no public listener or deployment.
