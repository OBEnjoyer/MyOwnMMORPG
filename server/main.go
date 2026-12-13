package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"sync"
	"time"

	"github.com/OBEnjoyer/MyOwnMMORPG/server/game"
	"github.com/coder/websocket"
	"github.com/coder/websocket/wsjson"
)

const maxClients = 16

// Each client has one bounded sender. Socket writes never hold the world lock.
type peer struct {
	out    chan any
	cancel context.CancelFunc
}

func (p peer) send(packet any) {
	select {
	case p.out <- packet:
	default:
		p.cancel()
	}
}

type hub struct {
	mu        sync.Mutex
	world     *game.World
	online    map[string]peer
	slots     chan struct{}
	heartbeat time.Duration
	accounts  *accountGate
	chatTimes map[string][]time.Time
}

func newHub(w *game.World) *hub {
	return &hub{world: w, online: map[string]peer{}, slots: make(chan struct{}, maxClients), heartbeat: 5 * time.Second, chatTimes: make(map[string][]time.Time)}
}

func (h *hub) advance(now time.Time) {
	h.mu.Lock()
	defer h.mu.Unlock()
	notices, err := h.world.Advance(now)
	if err != nil {
		log.Printf("advance: %v", err)
		for _, p := range h.online {
			p.send(problem{"error", "storage", "Save failed. Action canceled."})
		}
	} else {
		for _, n := range notices {
			h.online[n.Key].send(problem{"error", "busy", n.Message})
		}
	}
	h.world.Broadcast(now, func(k string, s game.State) {
		if p, ok := h.online[k]; ok {
			p.send(s)
		}
	})
}

func (h *hub) run(ctx context.Context) {
	clock := time.NewTicker(game.Step)
	defer clock.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-clock.C:
			h.advance(time.Now())
		}
	}
}

func (h *hub) join(name string, register func(game.Save) error, p peer) (string, error) {
	h.mu.Lock()
	defer h.mu.Unlock()
	var k string
	var err error
	if h.accounts == nil {
		k, err = h.world.Join(name)
	} else {
		k, err = h.world.JoinAccount(name, register)
	}
	if err != nil {
		return "", err
	}
	h.online[k] = p
	p.send(h.world.Snapshot(k, time.Now()))
	return k, nil
}

func (h *hub) leave(k string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	delete(h.online, k)
	h.world.Leave(k)
}

func write(ctx context.Context, c *websocket.Conn, msg any) error {
	ctx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	return wsjson.Write(ctx, c, msg)
}

func sendLoop(ctx context.Context, c *websocket.Conn, p peer, interval time.Duration) {
	defer p.cancel()
	var stream motionStream
	clock := time.NewTicker(interval)
	defer clock.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-clock.C:
			// Read runs concurrently and processes control frames. Cancel the
			// session if the client vanishes without closing its connection.
			pingCtx, done := context.WithTimeout(ctx, min(interval, 1500*time.Millisecond))
			err := c.Ping(pingCtx)
			done()
			if err != nil {
				return
			}
		case msg := <-p.out:
			switch value := msg.(type) {
			case motionMode:
				stream = motionStream{enabled: bool(value)}
				continue
			case game.State:
				msg = stream.packet(value)
			}
			if err := write(ctx, c, msg); err != nil {
				return
			}
		}
	}
}

func read(ctx context.Context, c *websocket.Conn) (game.Command, error) {
	typ, data, err := c.Read(ctx)
	if err != nil {
		return game.Command{}, err
	}
	if typ != websocket.MessageText {
		return game.Command{}, invalid
	}
	return decode(data)
}

func (h *hub) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	host, _, err := net.SplitHostPort(r.Host)
	if r.URL.Path != "/ws" || r.URL.RawQuery != "" {
		http.NotFound(w, r)
		return
	}
	if err != nil || host != "127.0.0.1" || len(r.Header.Values("Origin")) != 0 ||
		(h.accounts != nil && r.TLS == nil) {
		http.Error(w, "local desktop clients only", http.StatusForbidden)
		return
	}
	select {
	case h.slots <- struct{}{}:
		defer func() { <-h.slots }()
	default:
		http.Error(w, "village full", http.StatusServiceUnavailable)
		return
	}
	c, err := websocket.Accept(w, r, nil)
	if err != nil {
		return
	}
	defer c.CloseNow()
	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()
	p := peer{make(chan any, 8), cancel}
	k, err := h.handshake(ctx, c, p)
	if err != nil {
		if h.accounts != nil {
			write(ctx, c, problem{"error", "auth", "Could not enter Bellwater 1. Check your details and try again."})
			return
		}
		msg := problem{"error", "hello", err.Error()}
		if errors.Is(err, game.ErrStorage) {
			log.Printf("join: %v", err)
			msg = problem{"error", "storage", "Cannot save character."}
		}
		write(ctx, c, msg)
		return
	}
	if k == "" { // Account maintenance never joins the world.
		return
	}
	defer h.leave(k)
	c.SetReadLimit(1024)
	go sendLoop(ctx, c, p, h.heartbeat)
	window := time.Now()
	count := 0
	for {
		cmd, err := read(ctx, c)
		if err != nil && !errors.Is(err, invalid) {
			return
		}
		now := time.Now()
		if now.Sub(window) >= time.Second {
			window = now
			count = 0
		}
		count++
		if count > 20 {
			write(ctx, c, problem{"error", "rate", "Too many commands. Reconnect and try again."})
			return
		}
		if err == nil && cmd.Type == "motion" {
			p.send(motionMode(cmd.Enabled))
			continue
		}
		if err == nil {
			h.mu.Lock()
			if cmd.Type == "chat" {
				err = h.chat(k, cmd, now)
			} else {
				err = h.world.Order(k, cmd, now)
			}
			h.mu.Unlock()
		}
		if errors.Is(err, game.ErrStorage) {
			log.Printf("order: %v", err)
			p.send(problem{"error", "storage", "Save failed. No changes made."})
		} else if errors.Is(err, game.ErrBankStale) {
			p.send(problem{"error", "stale", game.ErrBankStale.Error()})
		} else if err != nil {
			p.send(problem{"error", "invalid", err.Error()})
		}
	}
}

func serve(ctx context.Context, port int, path string) error {
	listener, err := net.Listen("tcp4", fmt.Sprintf("127.0.0.1:%d", port))
	if err != nil {
		return err
	}
	defer listener.Close()
	db, world, err := openVillage(path)
	if err != nil {
		return err
	}
	defer db.Close()
	h := newHub(world)
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	server := &http.Server{Handler: h, ReadHeaderTimeout: 4 * time.Second, IdleTimeout: 10 * time.Second, MaxHeaderBytes: 8192,
		BaseContext: func(net.Listener) context.Context { return ctx }}
	go func() { <-ctx.Done(); server.Close() }()
	go h.run(ctx)
	log.Printf("Bellwater listening on ws://%s/ws", listener.Addr())
	if err := server.Serve(listener); !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}

func main() {
	port := flag.Int("port", 8787, "loopback TCP port")
	save := flag.String("save", "data/bellwater.db", "local village save")
	var destination string
	flag.Func("copy-save", "copy the stopped local village to a new file and exit", func(path string) error {
		if path == "" || destination != "" {
			return errors.New("specify one new destination")
		}
		destination = path
		return nil
	})
	flag.Parse()
	if destination != "" {
		if err := copyVillage(*save, destination, nil); err != nil {
			log.Fatal(err)
		}
		log.Print("Verified local village copy. The original is unchanged.")
		return
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	if err := serve(ctx, *port, *save); err != nil {
		log.Fatal(err)
	}
}
