#!/usr/bin/env python3
"""Universal Anugrah Dev AppLog Reader (.applog & legacy .udlog)."""

import os
import subprocess
import sys
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, Gtk  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent


def _resolve_decrypt_bin() -> Path:
    candidates = [
        SCRIPT_DIR / "applog-decrypt",
        SCRIPT_DIR / "target" / "release" / "applog-decrypt",
        Path("/usr/lib/applog-reader/applog-decrypt"),
    ]
    for c in candidates:
        if c.exists():
            return c
    return candidates[0]


def _resolve_default_key() -> Path:
    candidates = [
        Path.home() / ".config" / "anugrahdev" / "applog_private.key",
        Path.home() / ".config" / "untouchdesk-dev" / "udlog_private.key",
        SCRIPT_DIR / "keys" / "applog_private.key",
    ]
    for c in candidates:
        if c.exists():
            return c
    return candidates[0]


DECRYPT_BIN = _resolve_decrypt_bin()
DEFAULT_KEY = _resolve_default_key()

SCOPED_CSS = b"""
.applog-mono {
    font-family: monospace;
    font-size: 13px;
}
.applog-meta-bar {
    padding: 8px 14px;
    border-bottom: 1px solid alpha(currentColor, 0.12);
}
"""


class AppLogReader(Gtk.Window):
    def __init__(self, initial_file=None):
        super().__init__(title="AppLog Reader")
        self.set_default_size(960, 640)
        self.key_path = DEFAULT_KEY
        self.current_file = None
        self.full_text = ""

        provider = Gtk.CssProvider()
        provider.load_from_data(SCOPED_CSS)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(),
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )

        # Follow GNOME system light/dark preference natively
        try:
            scheme = subprocess.check_output(
                ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=1,
            ).strip()
            if "prefer-dark" in scheme:
                Gtk.Settings.get_default().set_property(
                    "gtk-application-prefer-dark-theme", True
                )
        except Exception:
            pass

        header = Gtk.HeaderBar()
        header.set_show_close_button(True)
        header.props.title = "AppLog Reader"
        header.props.subtitle = "Dekriptor log universal (.applog / .udlog)"
        self.set_titlebar(header)

        btn_open = Gtk.Button(label="Buka Log")
        btn_open.get_style_context().add_class("suggested-action")
        btn_open.connect("clicked", self.on_open_clicked)
        header.pack_start(btn_open)

        btn_key = Gtk.Button(label="Pilih Kunci")
        btn_key.connect("clicked", self.on_pick_key_clicked)
        header.pack_start(btn_key)

        btn_save_txt = Gtk.Button(label="Simpan .txt")
        btn_save_txt.connect("clicked", self.on_save_txt_clicked)
        header.pack_end(btn_save_txt)

        btn_copy = Gtk.Button(label="Salin Semua")
        btn_copy.connect("clicked", self.on_copy_clicked)
        header.pack_end(btn_copy)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.add(root)

        bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        bar.get_style_context().add_class("applog-meta-bar")
        self.meta_label = Gtk.Label(
            label="Pilih file .applog atau .udlog dari File Manager untuk mendekripsi."
        )
        self.meta_label.get_style_context().add_class("dim-label")
        self.meta_label.set_xalign(0)
        bar.pack_start(self.meta_label, True, True, 0)

        self.search_entry = Gtk.SearchEntry()
        self.search_entry.set_placeholder_text("Filter baris log...")
        self.search_entry.set_width_chars(28)
        self.search_entry.connect("search-changed", self.on_filter_changed)
        bar.pack_end(self.search_entry, False, False, 0)
        root.pack_start(bar, False, False, 0)

        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC)
        self.text_view = Gtk.TextView()
        self.text_view.set_editable(False)
        self.text_view.set_cursor_visible(False)
        self.text_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        self.text_view.set_left_margin(14)
        self.text_view.set_right_margin(14)
        self.text_view.set_top_margin(12)
        self.text_view.set_bottom_margin(12)
        self.text_view.get_style_context().add_class("applog-mono")
        self.buffer = self.text_view.get_buffer()
        scroll.add(self.text_view)
        root.pack_start(scroll, True, True, 0)

        if initial_file:
            self.load_log(Path(initial_file))

    def _show_error(self, message):
        dlg = Gtk.MessageDialog(
            transient_for=self,
            flags=0,
            message_type=Gtk.MessageType.ERROR,
            buttons=Gtk.ButtonsType.OK,
            text="Gagal Membuka Log",
        )
        dlg.format_secondary_text(message)
        dlg.run()
        dlg.destroy()

    def on_open_clicked(self, _btn):
        dlg = Gtk.FileChooserNative.new(
            "Pilih File Log Terenkripsi (.applog / .udlog)",
            self,
            Gtk.FileChooserAction.OPEN,
            "Buka",
            "Batal",
        )
        flt = Gtk.FileFilter()
        flt.set_name("Encrypted App Log (*.applog, *.udlog)")
        flt.add_pattern("*.applog")
        flt.add_pattern("*.udlog")
        dlg.add_filter(flt)

        flt_all = Gtk.FileFilter()
        flt_all.set_name("Semua File")
        flt_all.add_pattern("*")
        dlg.add_filter(flt_all)

        res = dlg.run()
        chosen = dlg.get_filename()
        dlg.destroy()
        if res == Gtk.ResponseType.ACCEPT and chosen:
            self.load_log(Path(chosen))

    def on_pick_key_clicked(self, _btn):
        dlg = Gtk.FileChooserNative.new(
            "Pilih File Kunci Privat Developer",
            self,
            Gtk.FileChooserAction.OPEN,
            "Pilih",
            "Batal",
        )
        res = dlg.run()
        chosen = dlg.get_filename()
        dlg.destroy()
        if res == Gtk.ResponseType.ACCEPT and chosen:
            self.key_path = Path(chosen)
            if self.current_file:
                self.load_log(self.current_file)
            else:
                self.meta_label.set_text(f"Kunci aktif: {self.key_path}")

    def load_log(self, file_path: Path):
        if not DECRYPT_BIN.exists():
            self._show_error(
                f"Binary dekriptor tidak ditemukan:\n{DECRYPT_BIN}\n\n"
                "Jalankan: cargo build --release --manifest-path \"~/Documents/Anugrah Dev/applog-reader/Cargo.toml\""
            )
            return

        if not self.key_path.exists():
            self._show_error(
                f"Kunci privat tidak ditemukan di:\n{self.key_path}\n\n"
                "Klik 'Pilih Kunci' untuk memilih lokasi backup kunci privat kamu."
            )
            return

        try:
            proc = subprocess.run(
                [str(DECRYPT_BIN), "decrypt", str(file_path), str(self.key_path)],
                capture_output=True,
                text=True,
                timeout=15,
            )
        except Exception as exc:
            self._show_error(str(exc))
            return

        if proc.returncode != 0:
            err = (proc.stderr or proc.stdout or "Unknown error").strip()
            self._show_error(err)
            return

        self.current_file = file_path
        self.full_text = proc.stdout
        size_kb = os.path.getsize(file_path) / 1024.0
        line_count = len(self.full_text.splitlines())
        self.meta_label.set_text(
            f"{file_path.name}  •  {line_count} baris  •  {size_kb:.1f} KB terenkripsi"
        )
        self.apply_filter()

    def on_filter_changed(self, _entry):
        self.apply_filter()

    def apply_filter(self):
        needle = self.search_entry.get_text().strip().lower()
        if not needle:
            self.buffer.set_text(self.full_text)
            return
        matched = [
            line for line in self.full_text.splitlines() if needle in line.lower()
        ]
        self.buffer.set_text("\n".join(matched))

    def on_copy_clicked(self, _btn):
        clipboard = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
        start, end = self.buffer.get_bounds()
        text = self.buffer.get_text(start, end, True)
        clipboard.set_text(text, -1)
        clipboard.store()

    def on_save_txt_clicked(self, _btn):
        if not self.full_text:
            return
        dlg = Gtk.FileChooserNative.new(
            "Simpan Hasil Dekripsi (.txt)",
            self,
            Gtk.FileChooserAction.SAVE,
            "Simpan",
            "Batal",
        )
        dlg.set_do_overwrite_confirmation(True)
        default_name = (
            f"{self.current_file.stem}.txt"
            if self.current_file
            else "applog-decrypted.txt"
        )
        dlg.set_current_name(default_name)
        res = dlg.run()
        out_name = dlg.get_filename()
        dlg.destroy()
        if res == Gtk.ResponseType.ACCEPT and out_name:
            Path(out_name).write_text(self.full_text, encoding="utf-8")


def main():
    initial = sys.argv[1] if len(sys.argv) > 1 else None
    win = AppLogReader(initial)
    win.connect("destroy", Gtk.main_quit)
    win.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
