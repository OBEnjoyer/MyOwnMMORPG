# Local prototype threat model

Protect character progress, exclusive access to live slots and the integrity
of shared rewards. A client may submit arbitrary bytes, disconnect, repeat a
command or send commands faster than the simulation. The local OS and save
directory are trusted. A name is a convenience for testing. Anyone with
local access can select an offline slot or edit its files.

| Threat | Required control | Evidence to collect |
| --- | --- | --- |
| Cross-site connection or exposed listener | Bind IPv4 loopback, reject browser origins and unexpected hosts | Refused upgrade tests and listener inspection |
| Unbounded input or slow peers | Frame, rate, connection, deadline and output limits | Invalid frames and slow receiver tests |
| Impossible movement or invented rewards | Resolve walkability, distance, timing and yields server-side | Grid invariants and rejected command tests |
| Double award or duplicate login | Serialize world changes, use one active name and a shared cooldown | Simultaneous clients and relog tests |
| Replaying a deposit or withdrawal | Bind both balances to the current character, check location and revision, commit both stacks together | [Rollback](server/game/bank_test.go) and [restart](server/bank_test.go) tests |
| Changing an offer after consent or settling it twice | Check participant, token, range and revision. Clear both confirmations on edits. Commit both balances together | [Conservation](server/game/exchange_test.go) and [two-socket](server/exchange_test.go) tests |
| Old account backup reactivates a spent code | In the pilot drill, match an independently held digest and invalidate it before starting a writable session | [Reopen tests](server/checkpoint_test.go). Protecting the index from rollback and resolving a crash are still pending |
| Save corruption or failed writes | Keep the last committed state, validate schema, refuse destructive recovery | Fault injection and restart tests |

Never expose this version through a tunnel or port forward. Before networked
release, require authenticated sessions, encrypted transport, authorization
tests, durable transactional storage, restore drills, resource budgets and
an independent review. Avoid logging raw frames or credentials.
