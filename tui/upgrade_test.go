package main

import (
	"bytes"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestUpgradeKeepsRuntimeAndBuildTrack(t *testing.T) {
	a := testApp(t, "llama-cpp")
	a.Category = "AI / LLM"
	a.Record = &InstallRecord{Release: "b100", Args: "LLAMA_GPU=cuda12 LLAMA_REF=nightly", Variant: "cuda12"}
	m := newModel([]App{a}, appsDir, "homelab", false)
	m.updates[a.Name] = appUpdate{State: updAvailable, Installed: "b100", Latest: "b200", Page: "02-build"}
	m.onKey(keyPress("u"))
	w := m.wiz
	if w == nil || w.page().items[w.cursor].Payload != "cuda12" {
		t.Fatal("upgrade did not open with saved GPU selection")
	}
	// The two asynchronous lookups may arrive in either order. The build
	// view stays active, and a newer version arriving since the check wins.
	m.wizardUpdate(wizItemsMsg{session: w.id, page: 2, items: items("nightly", "b300", "b200")})
	m.wizardUpdate(wizItemsMsg{session: w.id, page: 1, items: items("latest", "v9.0.0")})
	m.wizardKey("enter")
	if w.page().Name != "02-build" || w.page().items[w.cursor].Name != "b300" {
		t.Fatal("upgrade did not select the newest version on the installed track")
	}
	m.wizardKey("enter")
	if w.stage != stageConfirm || w.commandLine() != "homelab setup llama-cpp LLAMA_GPU=cuda12 LLAMA_REF=b300" {
		t.Fatalf("unexpected review: %s", w.commandLine())
	}
}

func TestUpgradeKeepsChecklistAndPinOnFetchFailure(t *testing.T) {
	a := testApp(t, "codex-cli")
	home := t.TempDir()
	if err := os.MkdirAll(filepath.Join(home, ".codex"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(home, ".codex", ".homelab-statusline"), nil, 0o644); err != nil {
		t.Fatal(err)
	}
	w, _ := newWizardSession(a, "setup", home)
	if !w.pages[1].checked[0] {
		t.Fatal("fixture did not detect prior statusline")
	}
	r := InstallRecord{Release: "1.0.0", Checklists: map[string][]string{"STATUSLINE": {"tmux-statusline"}}}
	if !w.prefillUpgrade(r, appUpdate{State: updAvailable, Latest: "1.1.0", Page: "00-release"}) {
		t.Fatal("prefill failed")
	}
	w.setItems(0, nil, errors.New("offline"))
	if got := w.commandLine(); got != "homelab setup codex-cli CODEX_RELEASE=1.1.0 STATUSLINE=tmux-statusline" {
		t.Fatalf("unexpected command: %s", got)
	}
	// Explicitly empty is distinct from an old record with no checklist.
	r.Checklists["STATUSLINE"] = nil
	w, _ = newWizardSession(a, "setup", home)
	w.prefillUpgrade(r, appUpdate{Latest: "1.1.0", Page: "00-release"})
	if w.pages[1].checked[0] || w.pages[1].checked[1] {
		t.Fatal("explicitly empty selection was lost")
	}
}

func TestOutdatedUsesPickerTracksAndCache(t *testing.T) {
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	saved := hostExecPath
	hostExecPath = ""
	t.Cleanup(func() { hostExecPath = saved })
	wizard := func(name, installed, cmd string) App {
		dir := t.TempDir()
		body := "Release\nChoose release\nsetup,build\narg|REF\nitems-cmd|" + cmd + "\n"
		if err := os.WriteFile(filepath.Join(dir, "00-release.buildarg"), []byte(body), 0o644); err != nil {
			t.Fatal(err)
		}
		return App{Name: name, HasWizard: true, WizardDir: dir, Record: &InstallRecord{Release: installed}}
	}
	apps := []App{
		wizard("old", "v1.0.0", "printf '%s\\n' latest v2.0.0-rc1 v1.2.0 v1.0.0"),
		wizard("current", "v1.2.0", "printf '%s\\n' latest v1.2.0"),
		wizard("moving", "latest", "printf '%s\\n' latest v1.2.0"),
		wizard("offline", "v1.0.0", "printf '%s\\n' latest"),
	}
	var stdout, stderr bytes.Buffer
	if err := reportOutdated(apps, true, &stdout, &stderr); err == nil {
		t.Fatal("failed check was not reported")
	}
	if got := strings.Fields(stdout.String()); strings.Join(got, " ") != "APP INSTALLED LATEST old v1.0.0 v1.2.0" {
		t.Fatalf("unexpected output: %s", &stdout)
	}
	if !strings.Contains(stderr.String(), "offline:") {
		t.Fatalf("missing failed app diagnostic: %s", &stderr)
	}
	if u, ok := readAppUpdateCache("old", "v1.0.0"); !ok || u.Page != "00-release" || u.Latest != "v1.2.0" {
		t.Fatalf("missing dashboard-compatible cache: %+v", u)
	}
}
