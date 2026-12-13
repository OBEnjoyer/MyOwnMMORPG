package main

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base32"
	"strings"

	bolt "go.etcd.io/bbolt"
)

// Optional in older account databases. No code or digest belongs to a
// character snapshot, the ordinary village, or the client settings.
var recoveryCodes = []byte("recovery-codes-v1")

type recoveryReply struct {
	Type string `json:"type"`
	Code string `json:"code"`
}

func validateRecovery(tx *bolt.Tx) error {
	b := tx.Bucket(recoveryCodes)
	if b == nil {
		return nil
	}
	return b.ForEach(func(k, v []byte) error {
		if len(v) != sha256.Size || tx.Bucket(identities).Get(k) == nil {
			return denied
		}
		return nil
	})
}

// Bind the digest to the same canonical account used by the login verifier.
func codeHash(k, code string) [sha256.Size]byte {
	return sha256.Sum256([]byte("bellwater/recovery/v1\x00" + k + "\x00" + code))
}

func checkRecovery(tx *bolt.Tx, k string, hash [sha256.Size]byte) bool {
	var stored [sha256.Size]byte
	found := false
	if b := tx.Bucket(recoveryCodes); b != nil {
		if raw := b.Get([]byte(k)); len(raw) == len(stored) {
			copy(stored[:], raw)
			found = true
		}
	}
	return subtle.ConstantTimeCompare(stored[:], hash[:]) == 1 && found
}

// Exclusive access spans verification and commit. Normal sign-ins hold
// shared access through join. Never rotate under a connected character.
func (h *hub) recovery(fields map[string]any) (recoveryReply, error) {
	a := h.accounts
	if a == nil || fields["world"] != worldID {
		return recoveryReply{}, denied
	}
	a.access.Lock()
	defer a.access.Unlock()
	name, _ := fields["username"].(string)
	k := strings.ToLower(name)
	var replacement *verifier
	var previous [sha256.Size]byte
	switch fields["type"] {
	case "issue_recovery":
		// Issuing or replacing a code requires the current password.
		if len(fields) != 4 {
			return recoveryReply{}, denied
		}
		login := map[string]any{"type": "login", "world": worldID, "username": name, "password": fields["password"]}
		if _, _, err := a.authorize(login); err != nil {
			return recoveryReply{}, denied
		}
	case "recover":
		code, _ := fields["code"].(string)
		password, _ := fields["new_password"].(string)
		if len(fields) != 5 || len(code) != 32 || password == code || !a.acquire(name, password) {
			return recoveryReply{}, denied
		}
		defer func() { <-a.workers }()
		previous = codeHash(k, code)
		var current verifier
		err := a.store.View(func(tx *bolt.Tx) error {
			if !checkRecovery(tx, k, previous) {
				return denied
			}
			raw := tx.Bucket(identities).Get([]byte(k))
			if len(raw) != len(current) || raw[0] != verifierVersion {
				return denied
			}
			copy(current[:], raw)
			return nil
		})
		if err != nil {
			return recoveryReply{}, denied
		}
		secret := []byte(password)
		defer clear(secret)
		digest := current.derive(secret)
		defer clear(digest)
		if subtle.ConstantTimeCompare(digest, current[1+saltLen:]) == 1 {
			return recoveryReply{}, denied
		}
		replacement = &verifier{verifierVersion}
		rand.Read(replacement[1 : 1+saltLen])
		fresh := replacement.derive(secret)
		copy(replacement[1+saltLen:], fresh)
		clear(fresh)
	default:
		return recoveryReply{}, denied
	}
	h.mu.Lock()
	_, online := h.online[k]
	h.mu.Unlock()
	if online {
		return recoveryReply{}, denied
	}

	var random [20]byte
	rand.Read(random[:])
	code := base32.StdEncoding.EncodeToString(random[:])
	next := codeHash(k, code)
	if err := a.store.Update(func(tx *bolt.Tx) error {
		return saveRecovery(tx, k, replacement, previous, next)
	}); err != nil {
		return recoveryReply{}, denied
	}
	return recoveryReply{"recovery", code}, nil
}

// The used code and password change together, before any reply is sent.
func saveRecovery(tx *bolt.Tx, k string, replacement *verifier, previous, next [sha256.Size]byte) error {
	ids := tx.Bucket(identities)
	if ids == nil || ids.Get([]byte(k)) == nil {
		return denied
	}
	if replacement != nil {
		if !checkRecovery(tx, k, previous) {
			return denied
		}
		if err := ids.Put([]byte(k), replacement[:]); err != nil {
			return err
		}
	}
	b, err := tx.CreateBucketIfNotExists(recoveryCodes)
	if err != nil {
		return err
	}
	return b.Put([]byte(k), next[:])
}
