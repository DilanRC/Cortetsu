package daemon

import (
	"sync/atomic"
	"testing"

	"github.com/DilanRC/Cortetsu/cortetsu/protocol/observehypr"
	"github.com/DilanRC/Cortetsu/cortetsu/protocol/policy"
)

func screencastOut(active string) observehypr.Output {
	return observehypr.Output{Type: "event", Event: &policy.Event{Type: "screencast_changed", Fields: map[string]string{"screencast_active": active}}}
}

// DND-01: overlapping shares are counted, and a lost stream forgets them so
// a share that ended unseen cannot hold do-not-disturb.
func TestScreencastCountSurvivesOverlapAndResetsOnLoss(t *testing.T) {
	var n atomic.Int32
	applyScreencast(&n, screencastOut("true"))
	applyScreencast(&n, screencastOut("true"))
	applyScreencast(&n, screencastOut("false"))
	if n.Load() != 1 {
		t.Fatalf("one share still running, got %d", n.Load())
	}
	applyScreencast(&n, observehypr.Output{Type: "unavailable"})
	applyScreencast(&n, observehypr.Output{Type: "resync_required"})
	if n.Load() != 0 {
		t.Fatalf("a lost stream must forget shares, got %d", n.Load())
	}
	applyScreencast(&n, screencastOut("false"))
	if n.Load() != 0 {
		t.Fatalf("an unmatched end must not go negative, got %d", n.Load())
	}
	applyScreencast(&n, observehypr.Output{Type: "event", Event: &policy.Event{Type: "focus_changed"}})
	if n.Load() != 0 {
		t.Fatal("other events do not change the count")
	}
}
