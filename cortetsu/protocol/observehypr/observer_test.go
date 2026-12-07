package observehypr

import (
	"bytes"
	"context"
	"encoding/json"
	"net"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestWhitelistDropsTitlesAddressesAndPasswords(t *testing.T) {
	now := time.Unix(200, 0)
	good, ok := Normalize("openwindow>>0xABC,1,kitty,secret BANK password", "s1", 1, 2, now)
	if !ok || good.Type != "window_opened" || good.Session != "s1" || good.Sequence != 2 {
		t.Fatalf("unexpected: %+v", good)
	}
	raw, _ := json.Marshal(good)
	for _, token := range []string{"BANK", "secret", "0xABC", "kitty"} {
		if bytes.Contains(raw, []byte(token)) {
			t.Fatalf("leaked %s", token)
		}
	}
	for _, kind := range []string{"windowtitlev2>>secret", "submapsecret>>secret", "exec>>rm -rf /", "workspace", "\x00>>data"} {
		if _, ok := Normalize(kind, "s1", 1, 2, now); ok {
			t.Fatalf("accepted %q", kind)
		}
	}
}

func TestSocketPathRejectsTraversal(t *testing.T) {
	for _, tc := range []struct{ dir, sig string }{{"/tmp", "../evil"}, {"relative", "s1"}, {"/tmp", "a/b"}, {"/tmp", ""}} {
		if _, err := SocketPath(tc.dir, tc.sig); err == nil {
			t.Fatalf("accepted: %v", tc)
		}
	}
	if _, err := SocketPath("/run/user/1000", "s1-arch"); err != nil {
		t.Fatal(err)
	}
}

type syncOutput struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (o *syncOutput) Write(p []byte) (int, error) {
	o.mu.Lock()
	defer o.mu.Unlock()
	return o.b.Write(p)
}
func (o *syncOutput) String() string { o.mu.Lock(); defer o.mu.Unlock(); return o.b.String() }

func TestReconnectResyncAndNoRawPayload(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "socket2.sock")
	l, err := net.Listen("unix", path)
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	var server sync.WaitGroup
	server.Add(1)
	go func() {
		defer server.Done()
		for n := 0; n < 2; n++ {
			c, err := l.Accept()
			if err != nil {
				return
			}
			_, _ = c.Write([]byte("openwindow>>secret title and password\nworkspacev2>>foo\n"))
			_ = c.Close()
		}
	}()
	out := &syncOutput{}
	result := make(chan error, 1)
	go func() {
		result <- (Observer{Session: "s1", Socket: path, ReconnectDelay: 10 * time.Millisecond}).Run(ctx, out)
	}()
	deadline := time.After(time.Second)
	for {
		if strings.Count(out.String(), `"type":"resync_required"`) >= 2 && strings.Count(out.String(), `"workspace_changed"`) >= 2 {
			cancel()
			break
		}
		select {
		case <-deadline:
			t.Fatalf("observer did not reconnect: %s", out.String())
		default:
			time.Sleep(time.Millisecond * 10)
		}
	}
	if err := <-result; err != nil {
		t.Fatal(err)
	}
	server.Wait()
	content := out.String()
	if strings.Contains(content, "password") || strings.Contains(content, "secret") || strings.Contains(content, "title") {
		t.Fatalf("leaked untrusted event: %s", content)
	}
	lines := strings.Split(strings.TrimSpace(content), "\n")
	var oldEpoch uint64
	for _, line := range lines {
		var o Output
		if err := json.Unmarshal([]byte(line), &o); err != nil {
			t.Fatal(err)
		}
		if o.Type == "resync_required" {
			if o.Epoch <= oldEpoch {
				t.Fatal("epoch did not advance")
			}
			oldEpoch = o.Epoch
		}
	}
	if oldEpoch < 2 {
		t.Fatalf("expected 2 epochs, got %d", oldEpoch)
	}
}

func TestSeparateSessionIdentity(t *testing.T) {
	at := time.Unix(200, 0)
	a, _ := Normalize("fullscreen>>1", "session_a", 1, 1, at)
	b, _ := Normalize("fullscreen>>1", "session_b", 1, 1, at)
	if a.Session == b.Session || a.Session != "session_a" || b.Session != "session_b" {
		t.Fatal("session identity collision")
	}
}

func TestDisconnectInvalidatesStateBeforeReconnectBackoff(t *testing.T) {
	path := filepath.Join(t.TempDir(), "socket2.sock")
	listener, err := net.Listen("unix", path)
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	go func() {
		conn, err := listener.Accept()
		if err == nil {
			conn.Close()
		}
	}()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	output := &syncOutput{}
	done := make(chan error, 1)
	go func() { done <- (Observer{Session: "one", Socket: path, ReconnectDelay: time.Second}).Run(ctx, output) }()
	deadline := time.Now().Add(300 * time.Millisecond)
	for !strings.Contains(output.String(), `"type":"unavailable"`) && time.Now().Before(deadline) {
		time.Sleep(5 * time.Millisecond)
	}
	cancel()
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(output.String(), `"type":"unavailable"`) {
		t.Fatal("disconnected owner remained current during backoff", output.String())
	}
}

func TestBoundedReconnectDelay(t *testing.T) {
	cases := []struct {
		name  string
		input time.Duration
		want  time.Duration
	}{
		{"unset", 0, 250 * time.Millisecond},
		{"negative", -time.Second, 250 * time.Millisecond},
		{"too_fast", time.Millisecond, 10 * time.Millisecond},
		{"minimum", 10 * time.Millisecond, 10 * time.Millisecond},
		{"ordinary", 750 * time.Millisecond, 750 * time.Millisecond},
		{"cap", 12 * time.Second, 10 * time.Second},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := boundedReconnectDelay(tc.input); got != tc.want {
				t.Fatalf("boundedReconnectDelay(%v) = %v; want %v", tc.input, got, tc.want)
			}
		})
	}
}

// Hyprland emits the legacy and v2 form of the same change; each accepted
// event costs three owner queries, so the legacy twin is dropped.
func TestLegacyTwinsOfV2EventsAreDropped(t *testing.T) {
	now := time.Now()
	for _, line := range []string{"activewindow>>kitty,title", "workspace>>2", "monitoradded>>HDMI-A-1", "monitorremoved>>HDMI-A-1"} {
		if _, ok := Normalize(line, "s1", 1, 1, now); ok {
			t.Fatalf("%q must be dropped: its v2 twin carries the same change", line)
		}
	}
	for _, line := range []string{"activewindowv2>>abc", "workspacev2>>2,2", "monitoraddedv2>>1,HDMI-A-1,desc", "monitorremovedv2>>1,HDMI-A-1,desc", "focusedmon>>eDP-1,2", "fullscreen>>1"} {
		if _, ok := Normalize(line, "s1", 1, 1, now); !ok {
			t.Fatalf("%q must be accepted", line)
		}
	}
}

// DND-01: only the sharing bit of a screencast event is kept.
func TestNormalizeScreencastKeepsOnlyState(t *testing.T) {
	at := time.Unix(1, 0)
	for line, want := range map[string]string{"screencast>>1,0": "true", "screencast>>0,1": "false"} {
		event, ok := Normalize(line, "s", 1, 1, at)
		if !ok || event.Type != "screencast_changed" || event.Fields["screencast_active"] != want || len(event.Fields) != 2 {
			t.Fatalf("%q -> %+v %v", line, event, ok)
		}
	}
	for _, line := range []string{"screencast>>", "screencast>>yes,0", "screencast>>2,0"} {
		if _, ok := Normalize(line, "s", 1, 1, at); ok {
			t.Fatalf("%q accepted", line)
		}
	}
}
