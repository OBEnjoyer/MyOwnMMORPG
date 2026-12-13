package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"os"
	"path/filepath"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	bolt "go.etcd.io/bbolt"
)

var bucket = []byte("bellwater")
var key = []byte("village")

type store struct {
	*bolt.DB
	village []byte
}

func openVillage(path string) (*store, *game.World, error) {
	return openStore(path, false)
}

func openStore(path string, accounts bool) (*store, *game.World, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		return nil, nil, err
	}
	file, err := os.Stat(path)
	fresh := errors.Is(err, os.ErrNotExist)
	if !fresh && err != nil {
		return nil, nil, err
	}
	if !fresh && file.Size() == 0 {
		return nil, nil, errors.New("refusing to overwrite an empty save file")
	}
	db, err := bolt.Open(path, 0600, &bolt.Options{Timeout: time.Second})
	if err != nil {
		return nil, nil, err
	}
	s := &store{DB: db, village: bucket}
	if accounts {
		s.village = accountWorld
	}
	var saved game.Save
	err = db.Update(func(tx *bolt.Tx) error {
		b, err := villageBucket(tx, accounts)
		if err != nil {
			return err
		}
		if b == nil {
			if !fresh {
				return errors.New("missing village bucket")
			}
			if accounts {
				if _, e := tx.CreateBucket(identities); e != nil {
					return e
				}
			}
			b, e := tx.CreateBucket(s.village)
			if e != nil {
				return e
			}
			saved = game.NewSave()
			return put(b, saved)
		}
		upgrade, err := readVillage(tx, b, accounts, &saved)
		if err != nil {
			return err
		}
		if upgrade {
			return put(b, saved)
		}
		return nil
	})
	if err != nil {
		db.Close()
		return nil, nil, err
	}
	w, err := game.New(saved, s.commit)
	if err != nil {
		db.Close()
		return nil, nil, err
	}
	return s, w, nil
}

// Local servers and offline copies must never expose account worlds.
func villageBucket(tx *bolt.Tx, accounts bool) (*bolt.Bucket, error) {
	if accounts && tx.Bucket(bucket) != nil ||
		!accounts && (tx.Bucket(accountWorld) != nil || tx.Bucket(identities) != nil || tx.Bucket(recoveryCodes) != nil) {
		return nil, errors.New("incompatible village mode")
	}
	if accounts {
		return tx.Bucket(accountWorld), nil
	}
	return tx.Bucket(bucket), nil
}

// Decode and validate the prospective upgrade in memory. Only a normal
// startup commits it. Copying an older save must preserve its exact bytes.
func readVillage(tx *bolt.Tx, b *bolt.Bucket, accounts bool, saved *game.Save) (upgrade bool, err error) {
	decoder := json.NewDecoder(bytes.NewReader(b.Get(key)))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(saved); err != nil {
		return false, err
	}
	if _, err := decoder.Token(); err != io.EOF {
		return false, errors.New("unexpected content after village")
	}
	if accounts {
		if err := validateIdentities(tx.Bucket(identities), *saved); err != nil {
			return false, err
		}
		if err := validateRecovery(tx); err != nil {
			return false, err
		}
	}
	if saved.Version >= 1 && saved.Version < game.SaveVersion {
		if saved.Version < 6 {
			saved.Contributors = make(map[string]string)
		}
		if err := saved.MigrateOccupancy(); err != nil {
			return false, err
		}
		if saved.Version < 8 {
			saved.MonsterReadyAt = make(map[string]int64)
		}
		if saved.Version < 10 {
			saved.Friends = make(map[string][]string)
		}
		saved.Version = game.SaveVersion
		upgrade = true
	}
	return upgrade, saved.Validate()
}

func put(b *bolt.Bucket, s game.Save) error {
	if err := s.Validate(); err != nil {
		return err
	}
	raw, err := json.Marshal(s)
	if err != nil {
		return err
	}
	return b.Put(key, raw)
}

func (s *store) commit(save game.Save) error {
	return s.Update(func(tx *bolt.Tx) error { return put(tx.Bucket(s.village), save) })
}
