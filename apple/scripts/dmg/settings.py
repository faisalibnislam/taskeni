# dmgbuild settings for Taskeni's disk image. make-dmg.sh passes app and art (render.swift's output folder).
# The window size and icon centres must match render.swift (Finder's top-left coordinates).
import os.path

app = defines["app"]  # noqa: F821 (dmgbuild provides `defines`)
art = defines["art"]  # noqa: F821
app_name = os.path.basename(app)

format = "UDZO"
compression_level = 9
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(art, "volume.icns")

background = os.path.join(art, "background.tiff")
window_rect = ((200, 120), (640, 520))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
include_icon_view_settings = True
arrange_by = None
icon_size = 128
text_size = 13
label_pos = "bottom"
icon_locations = {app_name: (180, 180), "Applications": (460, 180)}
hide_extensions = [app_name]
