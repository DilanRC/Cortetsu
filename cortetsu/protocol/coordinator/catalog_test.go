package coordinator

import (
	"testing"

	"github.com/DilanRC/Cortetsu/cortetsu/protocol/policy"
)

// Game mode follows a fullscreen window tagged "game"; a fullscreen video
// keeps do-not-disturb only.
func TestDefaultGameModeNeedsFullscreenGame(t *testing.T) {
	cases := []struct {
		name, fullscreen, game string
		want                   string // gamemode rule selected, "" for none
	}{
		{"video fullscreen", "true", "false", "non-game-gamemode-off"},
		{"game fullscreen", "true", "true", "fullscreen-gamemode-on"},
		{"game windowed", "false", "true", "fullscreen-gamemode-off"},
		{"desktop", "false", "false", "fullscreen-gamemode-off"},
	}
	for _, c := range cases {
		ev := policy.Event{Producer: "hyprland", Session: "s", Epoch: 1, Sequence: 1, EmittedAtUnixMs: 900, Domain: "hyprland", Type: "state.changed",
			Fields: map[string]string{"focused_fullscreen": c.fullscreen, "focused_game": c.game}}
		rules := DefaultRules()
		for i := range rules {
			rules[i].HysteresisMs = 0
		}
		decisions, err := policy.NewEngine().EvaluateAuthorized(1000, ev, rules, nil, map[string]bool{"gamemode": true, "notifications": true})
		if err != nil {
			t.Fatal(c.name, err)
		}
		got := ""
		for _, d := range decisions {
			if d.Resource == "gamemode" && d.Outcome == "SELECTED" {
				got = d.RuleID
			}
		}
		if got != c.want {
			t.Errorf("%s: gamemode rule %q, want %q (%v)", c.name, got, c.want, decisions)
		}
	}
}

// DND-01: sharing the screen turns do-not-disturb on, and leaving
// fullscreen while sharing does not turn it off.
func TestDefaultDndFollowsScreenSharing(t *testing.T) {
	cases := []struct {
		name, fullscreen, sharing string
		want                      string // notifications rule selected, "" for none
	}{
		{"sharing a window", "false", "true", "screencast-dnd-on"},
		{"sharing fullscreen", "true", "true", "fullscreen-dnd-on"},
		{"fullscreen only", "true", "false", "fullscreen-dnd-on"},
		{"desktop", "false", "false", "fullscreen-dnd-off"},
	}
	for _, c := range cases {
		ev := policy.Event{Producer: "hyprland", Session: "s", Epoch: 1, Sequence: 1, EmittedAtUnixMs: 900, Domain: "hyprland", Type: "state.changed",
			Fields: map[string]string{"focused_fullscreen": c.fullscreen, "focused_game": "false", "screencast_active": c.sharing}}
		rules := DefaultRules()
		for i := range rules {
			rules[i].HysteresisMs = 0
		}
		decisions, err := policy.NewEngine().EvaluateAuthorized(1000, ev, rules, nil, map[string]bool{"gamemode": true, "notifications": true})
		if err != nil {
			t.Fatal(c.name, err)
		}
		got, enabled := "", ""
		for _, d := range decisions {
			if d.Resource == "notifications" && d.Outcome == "SELECTED" {
				got = d.RuleID
			}
		}
		for _, r := range rules {
			if r.ID == got {
				enabled = string(r.Arguments)
			}
		}
		if got != c.want {
			t.Errorf("%s: dnd rule %q (%s), want %q (%v)", c.name, got, enabled, c.want, decisions)
		}
	}
}
