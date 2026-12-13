package main

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"errors"
	"strings"
	"sync"
	"time"
	"unicode/utf8"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	"github.com/coder/websocket"
	bolt "go.etcd.io/bbolt"
	"golang.org/x/crypto/argon2"
)

// Only the isolated TLS harness creates an account hub. There is deliberately
// no runtime switch to turn the local playtest into an account server.
var (
	accountWorld = []byte("account-world")
	identities   = []byte("identities")
	denied       = errors.New("account unavailable")
)

const (
	worldID         = game.WorldID
	worldName       = game.WorldName
	saltLen         = 16
	digestLen       = 32
	verifierVersion = 1 // Argon2id, two passes, 32 MiB, one lane
)

// One version byte, fresh random salt, then a fixed-size digest. Untrusted
// input and stored records cannot raise the cost parameters.
type verifier [1 + saltLen + digestLen]byte

func (v *verifier) derive(password []byte) []byte {
	return argon2.IDKey(password, v[1:1+saltLen], 2, 32*1024, 1, digestLen)
}

func validateIdentities(b *bolt.Bucket, s game.Save) error {
	if b == nil {
		return denied
	}
	count := 0
	err := b.ForEach(func(k, v []byte) error {
		if _, ok := s.Slots[string(k)]; !ok || len(v) != len(verifier{}) || v[0] != verifierVersion {
			return denied
		}
		count++
		return nil
	})
	if err != nil || count != len(s.Slots) {
		return denied
	}
	return nil
}

type accountGate struct {
	store   *store
	workers chan struct{}
	// Keep a verified sign-in and its world join together relative to
	// credential rotation. This lock never blocks the village clock.
	access   sync.RWMutex
	mu       sync.Mutex
	window   time.Time
	attempts int
}

func openAccountVillage(path string) (*store, *hub, error) {
	db, w, err := openStore(path, true)
	if err != nil {
		return nil, nil, err
	}
	h := newHub(w)
	h.accounts = &accountGate{store: db, workers: make(chan struct{}, 2)}
	return db, h, nil
}

// This pilot has a single loopback source. Limit aggregate attempts across
// connections and cap concurrent memory use independently of gameplay.
func (a *accountGate) allow(now time.Time) bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	if now.Sub(a.window) >= time.Minute {
		a.window, a.attempts = now, 0
	}
	if a.attempts >= 12 {
		return false
	}
	a.attempts++
	return true
}

func (a *accountGate) register(k string, record verifier) func(game.Save) error {
	return func(s game.Save) error {
		return a.store.Update(func(tx *bolt.Tx) error {
			b := tx.Bucket(identities)
			if b == nil || b.Get([]byte(k)) != nil {
				return denied
			}
			if err := b.Put([]byte(k), record[:]); err != nil {
				return err
			}
			if err := validateIdentities(b, s); err != nil {
				return err
			}
			return put(tx.Bucket(accountWorld), s)
		})
	}
}

func (a *accountGate) acquire(name, password string) bool {
	n := utf8.RuneCountInString(password)
	if !game.ValidName(name) || n < 15 || n > 128 || !a.allow(time.Now()) {
		return false
	}
	select {
	case a.workers <- struct{}{}:
		return true
	default:
		return false
	}
}

// Do hashing outside the world lock. Always derive once for a well-formed
// request, including an unknown username or duplicate registration.
func (a *accountGate) authorize(fields map[string]any) (string, func(game.Save) error, error) {
	op, _ := fields["type"].(string)
	name, _ := fields["username"].(string)
	password, _ := fields["password"].(string)
	if len(fields) != 4 || fields["world"] != worldID || (op != "login" && op != "register") ||
		!a.acquire(name, password) {
		return "", nil, denied
	}
	defer func() { <-a.workers }()
	k := strings.ToLower(name)
	var v verifier
	v[0] = verifierVersion
	rand.Read(v[1 : 1+saltLen])
	found := false
	err := a.store.View(func(tx *bolt.Tx) error {
		b := tx.Bucket(identities)
		if b == nil {
			return denied
		}
		if raw := b.Get([]byte(k)); raw != nil {
			if len(raw) != len(v) || raw[0] != verifierVersion {
				return denied
			}
			copy(v[:], raw)
			found = true
		}
		return nil
	})
	if err != nil {
		return "", nil, denied
	}
	secret := []byte(password)
	digest := v.derive(secret)
	clear(secret)
	defer clear(digest)
	if op == "register" && !found {
		copy(v[1+saltLen:], digest)
		return name, a.register(k, v), nil
	}
	if subtle.ConstantTimeCompare(digest, v[1+saltLen:]) != 1 || !found || op != "login" {
		return "", nil, denied
	}
	return name, nil, nil
}

type realm struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

type availability struct {
	Type          string  `json:"type"`
	Mode          string  `json:"mode"`
	Worlds        []realm `json:"worlds"`
	AuthAvailable bool    `json:"auth_available"`
}

func (h *hub) handshake(ctx context.Context, c *websocket.Conn, p peer) (string, error) {
	c.SetReadLimit(512)
	info := availability{"availability", "local", []realm{{worldID, worldName}}, false}
	if h.accounts != nil {
		c.SetReadLimit(2048)
		info.Mode, info.AuthAvailable = "account", true
	}
	for i, wait := range []time.Duration{5 * time.Second, 90 * time.Second} {
		readCtx, cancel := context.WithTimeout(ctx, wait)
		kind, raw, err := c.Read(readCtx)
		cancel()
		if err != nil || kind != websocket.MessageText {
			return "", invalid
		}
		fields, err := parseFields(raw)
		clear(raw)
		if err != nil {
			return "", invalid
		}
		if fields["type"] == "availability" && len(fields) == 1 && i == 0 {
			if err := write(ctx, c, info); err != nil {
				return "", invalid
			}
			continue
		}
		if h.accounts == nil {
			name, _ := fields["name"].(string)
			if fields["type"] != "hello" || len(fields) != 2 || name == "" {
				return "", errors.New("Send your character name first.")
			}
			return h.join(name, nil, p)
		}
		if i == 0 {
			return "", denied
		}
		if fields["type"] == "issue_recovery" || fields["type"] == "recover" {
			reply, err := h.recovery(fields)
			clear(fields)
			if err != nil {
				return "", denied
			}
			// A recovery response ends the socket without a game session.
			_ = write(ctx, c, reply)
			return "", nil
		}
		h.accounts.access.RLock()
		defer h.accounts.access.RUnlock()
		name, register, err := h.accounts.authorize(fields)
		clear(fields)
		if err != nil {
			return "", denied
		}
		return h.join(name, register, p)
	}
	return "", invalid
}
