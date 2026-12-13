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
		// A local server, including older versions, must never see account saves.
		if accounts && tx.Bucket(bucket) != nil ||
			!accounts && (tx.Bucket(accountWorld) != nil || tx.Bucket(identities) != nil) {
			return errors.New("incompatible village mode")
		}
		b := tx.Bucket(s.village)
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
		decoder := json.NewDecoder(bytes.NewReader(b.Get(key)))
		decoder.DisallowUnknownFields()
		if err := decoder.Decode(&saved); err != nil {
			return err
		}
		if _, err := decoder.Token(); err != io.EOF {
			return errors.New("unexpected content after village")
		}
		if accounts {
			if err := validateIdentities(tx.Bucket(identities), saved); err != nil {
				return err
			}
		}
		if saved.Version >= 1 && saved.Version < game.SaveVersion {
			// New counters, equipment and timers start at their zero values.
			// Validate and upgrade the record in this transaction.
			if saved.Version < 6 {
				saved.Contributors = make(map[string]string)
			}
			if err := saved.MigrateOccupancy(); err != nil {
				return err
			}
			if saved.Version < 8 {
				saved.MonsterReadyAt = make(map[string]int64)
			}
			if saved.Version < 10 {
				saved.Friends = make(map[string][]string)
			}
			saved.Version = game.SaveVersion
			return put(b, saved)
		}
		return saved.Validate()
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
