class_name NeonGlassStyle
extends RefCounted
## Shared Neon-Glassmorphism HUD style & layout builders used 1:1 by both
## [HomeEditorUi] (apartment builder) and [BuildDock] (world editor).
## Every color derives strictly from [NeonPalette].


static func glass(
	border: Color = Color(NeonPalette.NEON_CYAN, 0.44),
	radius: int = 7,
	pad_x: float = 6.0,
	pad_y: float = 4.0,
	fill_alpha: float = 0.86,
	_glow_alpha: float = 0.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.FOG, 0.24), fill_alpha)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func empty_box(pad_x: float = 4.0, pad_y: float = 2.0) -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


## Attaches an exact SDF rounded neon background + contour-hugging glow behind [param b].
static func attach_sdf(
	b: Button,
	active: bool,
	radius: float = 6.0,
	accent: Color = NeonPalette.NEON_VIOLET,
	pill_idle: bool = false,
	is_card: bool = false
) -> NeonSdfBg:
	var empty := empty_box(0.0, 0.0)
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", empty)
	b.add_theme_stylebox_override("pressed", empty)
	b.add_theme_stylebox_override("focus", empty)
	b.add_theme_stylebox_override("disabled", empty)
	var fl: Color
	var fr: Color
	var bd: Color
	var gl: Color
	var sheen := 0.06
	var bw := 1.0
	if active:
		if is_card:
			fl = Color(NeonPalette.FOG.lerp(accent, 0.34), 0.90)
			fr = Color(NeonPalette.NIGHT_SKY.lerp(accent, 0.28), 0.90)
			bd = accent.lerp(NeonPalette.NEON_PINK, 0.45)
			gl = Color(bd, 0.48)
			bw = 1.35
			sheen = 0.09
		else:
			var hi := (
				accent.lerp(NeonPalette.NEON_PINK, 0.40)
				if accent == NeonPalette.NEON_VIOLET
				else accent
			)
			fl = Color(NeonPalette.FOG.lerp(hi, 0.62), 0.94)
			fr = Color(NeonPalette.FOG.lerp(accent, 0.46), 0.94)
			bd = hi.lerp(NeonPalette.UI_TEXT, 0.28)
			gl = Color(hi, 0.46)
			bw = 1.15
			sheen = 0.11
	elif is_card:
		fl = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.NEON_VIOLET, 0.10), 0.86)
		fr = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.NEON_VIOLET, 0.05), 0.86)
		bd = Color(NeonPalette.NEON_VIOLET, 0.30)
		gl = Color(NeonPalette.NEON_CYAN, 0.0)
		sheen = 0.03
	elif pill_idle:
		fl = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.FOG, 0.26), 0.80)
		fr = fl
		bd = Color(NeonPalette.NEON_VIOLET, 0.36)
		gl = Color(NeonPalette.NEON_VIOLET, 0.0)
		sheen = 0.03
	else:
		fl = Color(0.0, 0.0, 0.0, 0.0)
		fr = fl
		bd = Color(0.0, 0.0, 0.0, 0.0)
		gl = Color(0.0, 0.0, 0.0, 0.0)
		sheen = 0.0
	var bg := NeonSdfBg.new(fl, fr, bd, gl, radius, bw, 5.0 if active else 2.0, 2.3, sheen)
	b.add_child(bg)
	b.mouse_entered.connect(
		func() -> void:
			if not active:
				bg.set_colors(
					Color(NeonPalette.ASPHALT.lerp(NeonPalette.FOG, 0.45), 0.78),
					Color(NeonPalette.ASPHALT.lerp(NeonPalette.FOG, 0.30), 0.78),
					Color(NeonPalette.NEON_CYAN, 0.65),
					Color(NeonPalette.NEON_CYAN, 0.20),
					0.05
				)
	)
	b.mouse_exited.connect(
		func() -> void:
			if not active:
				bg.set_colors(fl, fr, bd, gl, sheen)
	)
	return bg


static func lbl(
	parent: Node, text: String, sz: int, col: Color, medium: bool = false, mono: bool = false
) -> Label:
	var l := Label.new()
	l.text = text
	var f: Font = (
		(UiFonts.mono_medium() if medium else UiFonts.mono())
		if mono
		else (UiFonts.sans_medium() if medium else UiFonts.sans())
	)
	if f != null:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


## Formats an integer with German thousand dots (`1.250.750`).
static func format_num(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i: int in range(s.length() - 1, -1, -1):
		if c > 0 and c % 3 == 0:
			out = "." + out
		out = s[i] + out
		c += 1
	return ("-" if neg else "") + out


static func nav_btn(
	icon: StringName, text: String, active: bool, cb: Callable, pill_bg: bool = false
) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	attach_sdf(b, active, 6.0, NeonPalette.NEON_VIOLET, pill_bg, false)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 3)
	b.add_child(h)
	var ic := NeonVectorIcon.new(
		icon, NeonPalette.UI_TEXT if active else NeonPalette.UI_TEXT_DIM, 8.0, 1.1
	)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var tl := lbl(h, text, 6, NeonPalette.UI_TEXT if active else NeonPalette.UI_TEXT_DIM, active)
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(float(text.length()) * 4.3 + 24.0, 17.0)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func sidebar_btn(
	icon: StringName, text: String, active: bool, cb: Callable, width: float = 78.0
) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(width, 17.0)
	attach_sdf(b, active, 5.0, NeonPalette.NEON_VIOLET, false, false)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 6.0
	h.add_theme_constant_override("separation", 5)
	b.add_child(h)
	var ic := NeonVectorIcon.new(
		icon,
		NeonPalette.UI_TEXT if active else NeonPalette.NEON_CYAN.lerp(NeonPalette.UI_TEXT, 0.35),
		10.0,
		1.15
	)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var tl := lbl(h, text, 6, NeonPalette.UI_TEXT if active else NeonPalette.UI_TEXT_DIM, active)
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func icon_tool_btn(
	icon: StringName,
	tip: String,
	active: bool,
	col: Color,
	cb: Callable,
	side: Vector2 = Vector2(20.0, 18.0),
	accent: Color = NeonPalette.NEON_VIOLET,
	tile: bool = false
) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size = side
	attach_sdf(b, active, 5.0, accent, tile, false)
	var ic := NeonVectorIcon.new(icon, NeonPalette.UI_TEXT if active else col, 10.0, 1.2)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(ic)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## Builds the floating 4-pill top bar matching the reference mockup.
## Returns `{sub_lbl, cash_lbl, delta_lbl, stat_lbl, stat_sub, nav_row, time_lbl}`.
static func build_top_bar(
	root: Control, subtitle: String, nav_items: Array, speed_cb: Callable = Callable()
) -> Dictionary:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 6.0
	bar.offset_right = -6.0
	bar.offset_top = 5.0
	bar.add_theme_constant_override("separation", 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	# 1. Logo pill
	var logo_p := PanelContainer.new()
	logo_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_VIOLET, 0.55), 8, 6.0, 3.0, 0.86, 0.35)
	)
	bar.add_child(logo_p)
	var lh := HBoxContainer.new()
	lh.add_theme_constant_override("separation", 5)
	logo_p.add_child(lh)
	var sky := NeonVectorIcon.new(&"skyline", NeonPalette.NEON_PINK, 15.0, 1.2)
	sky.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lh.add_child(sky)
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override("separation", 0)
	lh.add_child(lc)
	lbl(lc, "NIVO CITY", 7, NeonPalette.UI_TEXT, true)
	var sub_lbl := lbl(lc, subtitle, 5, NeonPalette.UI_TEXT_DIM)
	# 2. Cash + Stat pill
	var eco_p := PanelContainer.new()
	eco_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_CYAN, 0.35), 8, 7.0, 3.0, 0.84)
	)
	bar.add_child(eco_p)
	var eh := HBoxContainer.new()
	eh.add_theme_constant_override("separation", 6)
	eco_p.add_child(eh)
	var c_ic := NeonVectorIcon.new(&"coins", NeonPalette.NEON_YELLOW, 12.0, 1.2)
	c_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eh.add_child(c_ic)
	var cc := VBoxContainer.new()
	cc.add_theme_constant_override("separation", 0)
	eh.add_child(cc)
	var cash_lbl := lbl(cc, "0 CR", 6, NeonPalette.UI_TEXT, true, true)
	var delta_lbl := lbl(cc, "", 5, NeonPalette.NEON_GREEN, false, true)
	var pop_p := PanelContainer.new()
	pop_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_CYAN, 0.35), 8, 7.0, 3.0, 0.84)
	)
	bar.add_child(pop_p)
	eh = HBoxContainer.new()
	eh.add_theme_constant_override("separation", 6)
	pop_p.add_child(eh)
	var p_ic := NeonVectorIcon.new(&"people", NeonPalette.NEON_CYAN, 12.0, 1.2)
	p_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eh.add_child(p_ic)
	var pc := VBoxContainer.new()
	pc.add_theme_constant_override("separation", 0)
	eh.add_child(pc)
	var stat_lbl := lbl(pc, "0", 6, NeonPalette.UI_TEXT, true, true)
	var stat_sub := lbl(pc, "", 5, NeonPalette.NEON_GREEN)
	# 3. Center navigation pill
	var nav_wrap := CenterContainer.new()
	nav_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(nav_wrap)
	var nav_p := PanelContainer.new()
	nav_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_VIOLET, 0.45), 9, 4.0, 2.0, 0.86, 0.2)
	)
	nav_wrap.add_child(nav_p)
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 3)
	nav_p.add_child(nav_row)
	for item: Array in nav_items:
		nav_row.add_child(
			nav_btn(item[0] as StringName, str(item[1]), bool(item[2]), item[3] as Callable)
		)
	# 4. Weather + Clock + Controls pill
	var clk_p := PanelContainer.new()
	clk_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_CYAN, 0.35), 8, 6.0, 3.0, 0.84)
	)
	bar.add_child(clk_p)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 6)
	clk_p.add_child(ch)
	var sun := NeonVectorIcon.new(&"sun", NeonPalette.NEON_YELLOW, 11.0, 1.1)
	sun.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch.add_child(sun)
	var tc := VBoxContainer.new()
	tc.add_theme_constant_override("separation", 0)
	ch.add_child(tc)
	var time_lbl := lbl(tc, "", 6, NeonPalette.UI_TEXT, true, true)
	var date_lbl := lbl(tc, "", 4, NeonPalette.UI_TEXT_DIM)
	var spd := HBoxContainer.new()
	spd.add_theme_constant_override("separation", 2)
	ch.add_child(spd)
	for pair: Array in [[&"pause", "Pause", 0], [&"play", "Spielen", 1], [&"ffwd", "Schnell", 2]]:
		var cb := (func() -> void: speed_cb.call(pair[2])) if speed_cb.is_valid() else Callable()
		spd.add_child(
			icon_tool_btn(
				pair[0] as StringName,
				str(pair[1]),
				false,
				NeonPalette.NEON_CYAN,
				cb,
				Vector2(13.0, 14.0)
			)
		)
	return {
		"sub_lbl": sub_lbl,
		"cash_lbl": cash_lbl,
		"delta_lbl": delta_lbl,
		"stat_lbl": stat_lbl,
		"stat_sub": stat_sub,
		"nav_row": nav_row,
		"time_lbl": time_lbl,
		"date_lbl": date_lbl,
	}


## Builds the floating 5-icon camera pill top-right below the weather pill.
static func build_camera_pill(root: Control, items: Array) -> HBoxContainer:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.offset_top = 34.0
	p.offset_right = -6.0
	p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_CYAN, 0.45), 7, 4.0, 2.0, 0.84, 0.25)
	)
	root.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	p.add_child(row)
	for it: Array in items:
		row.add_child(
			icon_tool_btn(
				it[0] as StringName,
				str(it[1]),
				bool(it[2]),
				NeonPalette.UI_TEXT,
				it[3] as Callable,
				Vector2(18.0, 16.0),
				NeonPalette.NEON_CYAN
			)
		)
	return row


## Builds the bottom-most 3-pill strip: Cost (left), Tools (center), Hotkeys (right).
static func build_bottom_chrome(root: Control, cost_title: String, hotkeys: Array) -> Dictionary:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 8.0
	bar.offset_right = -8.0
	bar.offset_bottom = -5.0
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.add_theme_constant_override("separation", 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	# 1. Cost pill (bottom-left)
	var cost_p := PanelContainer.new()
	cost_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_VIOLET, 0.45), 8, 7.0, 3.0, 0.86)
	)
	bar.add_child(cost_p)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 5)
	cost_p.add_child(ch)
	var cic := NeonVectorIcon.new(
		&"cube", NeonPalette.NEON_VIOLET.lerp(NeonPalette.NEON_CYAN, 0.35), 12.0, 1.2
	)
	cic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch.add_child(cic)
	var cc := VBoxContainer.new()
	cc.add_theme_constant_override("separation", 0)
	ch.add_child(cc)
	lbl(cc, cost_title, 5, NeonPalette.NEON_CYAN.lerp(NeonPalette.UI_TEXT, 0.4))
	var cost_lbl := lbl(cc, "0 CR", 8, NeonPalette.NEON_GREEN, true)
	# 2. Center standalone tool pill
	var tw := CenterContainer.new()
	tw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(tw)
	var tool_p := PanelContainer.new()
	tool_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_CYAN, 0.42), 8, 4.0, 2.0, 0.88, 0.25)
	)
	tw.add_child(tool_p)
	var tool_row := HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 3)
	tool_p.add_child(tool_row)
	# 3. Hotkey legend pill (bottom-right)
	var hk_p := PanelContainer.new()
	hk_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_VIOLET, 0.35), 8, 6.0, 3.0, 0.82)
	)
	bar.add_child(hk_p)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 6)
	hk_p.add_child(hh)
	for hk: Array in hotkeys:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 3)
		hh.add_child(pair)
		var kp := PanelContainer.new()
		kp.add_theme_stylebox_override(
			"panel", glass(Color(NeonPalette.SIDEWALK_JOINT, 0.75), 3, 3.0, 1.0, 0.9)
		)
		pair.add_child(kp)
		lbl(kp, str(hk[0]), 5, NeonPalette.UI_TEXT, true, true)
		var kl := lbl(pair, str(hk[1]), 6, NeonPalette.UI_TEXT)
		kl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return {"cost_lbl": cost_lbl, "tool_row": tool_row}


## Builds the wide lower glass catalog panel (sub-category tabs + search bar + card strip with arrows).
static func build_catalog_shell(root: Control) -> Dictionary:
	var outer := PanelContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	outer.offset_left = 8.0
	outer.offset_right = -8.0
	outer.offset_bottom = -32.0
	outer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	outer.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_CYAN, 0.42), 9, 5.0, 4.0, 0.84, 0.32)
	)
	root.add_child(outer)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	outer.add_child(col)
	# Top filter + search bar
	var top_p := PanelContainer.new()
	top_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_VIOLET, 0.35), 6, 4.0, 2.0, 0.72)
	)
	col.add_child(top_p)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 4)
	top_p.add_child(th)
	var sub_scroll := ScrollContainer.new()
	sub_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_scroll.custom_minimum_size.y = 21.0
	sub_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sub_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	th.add_child(sub_scroll)
	var sub_m := MarginContainer.new()
	sub_m.add_theme_constant_override("margin_left", 4)
	sub_m.add_theme_constant_override("margin_right", 4)
	sub_m.add_theme_constant_override("margin_top", 3)
	sub_m.add_theme_constant_override("margin_bottom", 3)
	sub_scroll.add_child(sub_m)
	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 4)
	sub_m.add_child(sub_row)
	var search_p := PanelContainer.new()
	search_p.custom_minimum_size = Vector2(118.0, 15.0)
	search_p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.SIDEWALK_JOINT, 0.65), 5, 4.0, 1.0, 0.9)
	)
	th.add_child(search_p)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 3)
	search_p.add_child(sh)
	var sic := NeonVectorIcon.new(&"search", NeonPalette.UI_TEXT_DIM, 8.0, 1.1)
	sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(sic)
	var search := LineEdit.new()
	search.placeholder_text = "Suchen ..."
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.add_theme_font_size_override("font_size", 5)
	search.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	search.add_theme_color_override("font_placeholder_color", NeonPalette.UI_TEXT_DIM)
	search.add_theme_stylebox_override("normal", glass(Color.TRANSPARENT, 0, 0.0, 0.0, 0.0))
	search.add_theme_stylebox_override("focus", glass(Color.TRANSPARENT, 0, 0.0, 0.0, 0.0))
	sh.add_child(search)
	# Card strip with < / > arrows
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 3)
	col.add_child(strip)
	var card_scroll := ScrollContainer.new()
	card_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_scroll.custom_minimum_size.y = 76.0
	card_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var btn_l := icon_tool_btn(
		&"chevron_l",
		"Links scrollen",
		false,
		NeonPalette.UI_TEXT_DIM,
		func() -> void:
			card_scroll.scroll_horizontal = maxi(0, card_scroll.scroll_horizontal - 160),
		Vector2(12.0, 68.0)
	)
	strip.add_child(btn_l)
	strip.add_child(card_scroll)
	var card_m := MarginContainer.new()
	card_m.add_theme_constant_override("margin_left", 5)
	card_m.add_theme_constant_override("margin_right", 5)
	card_m.add_theme_constant_override("margin_top", 4)
	card_m.add_theme_constant_override("margin_bottom", 4)
	card_scroll.add_child(card_m)
	var card_row := HBoxContainer.new()
	card_row.add_theme_constant_override("separation", 5)
	card_m.add_child(card_row)
	var btn_r := icon_tool_btn(
		&"chevron_r",
		"Rechts scrollen",
		false,
		NeonPalette.UI_TEXT_DIM,
		func() -> void: card_scroll.scroll_horizontal += 160,
		Vector2(12.0, 68.0)
	)
	strip.add_child(btn_r)
	return {
		"panel": outer,
		"sub_row": sub_row,
		"search": search,
		"card_scroll": card_scroll,
		"card_row": card_row,
	}


## Builds the floating left vertical category sidebar panel matching the reference mockup.
static func build_sidebar(root: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	p.offset_left = 6.0
	p.offset_top = 46.0
	p.add_theme_stylebox_override(
		"panel", glass(Color(NeonPalette.NEON_CYAN, 0.36), 8, 4.0, 5.0, 0.84, 0.2)
	)
	root.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	p.add_child(col)
	return col


## Builds a sub-category tab chip inside the catalog top bar.
static func sub_tab(icon: StringName, text: String, active: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	attach_sdf(b, active, 5.0, NeonPalette.NEON_VIOLET, true, false)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 3)
	b.add_child(h)
	var ic := NeonVectorIcon.new(
		icon,
		NeonPalette.UI_TEXT if active else NeonPalette.NEON_CYAN.lerp(NeonPalette.UI_TEXT, 0.35),
		8.0,
		1.0
	)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var tl := lbl(h, text, 5, NeonPalette.UI_TEXT, active)
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(float(text.length()) * 3.8 + 22.0, 15.0)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## Builds a rounded neon-glass catalog card with optional favorite heart, thumbnail/swatch, title & price.
static func item_card(
	title: String,
	price_text: String,
	tex: Texture2D,
	swatch: Variant,
	active: bool,
	is_fav: bool,
	pick_cb: Callable,
	fav_cb: Callable
) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(68.0, 68.0)
	attach_sdf(b, active, 6.0, NeonPalette.NEON_VIOLET, false, true)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 3.0
	col.offset_right = -3.0
	col.offset_top = 3.0
	col.offset_bottom = -2.0
	col.add_theme_constant_override("separation", 1)
	b.add_child(col)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(tr)
	elif swatch is Color:
		var sw := PanelContainer.new()
		sw.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = swatch as Color
		sb.set_corner_radius_all(4)
		sw.add_theme_stylebox_override("panel", sb)
		col.add_child(sw)
	var nl := lbl(col, title, 5, NeonPalette.UI_TEXT, active)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var pr := HBoxContainer.new()
	pr.alignment = BoxContainer.ALIGNMENT_CENTER
	pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pr.add_theme_constant_override("separation", 2)
	col.add_child(pr)
	if not price_text.is_empty():
		var dot := NeonVectorIcon.new(&"coins", NeonPalette.NEON_YELLOW, 7.0, 1.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pr.add_child(dot)
		lbl(pr, price_text, 5, NeonPalette.NEON_YELLOW.lerp(NeonPalette.UI_TEXT, 0.45), true)
	if fav_cb.is_valid():
		var fb := Button.new()
		fb.focus_mode = Control.FOCUS_NONE
		fb.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		fb.offset_left = -13.0
		fb.offset_top = 2.0
		fb.offset_right = -2.0
		fb.offset_bottom = 13.0
		fb.add_theme_stylebox_override("normal", glass(Color.TRANSPARENT, 3, 0.0, 0.0, 0.0))
		fb.add_theme_stylebox_override("hover", glass(Color.TRANSPARENT, 3, 0.0, 0.0, 0.0))
		var hi := NeonVectorIcon.new(
			&"heart_fill" if is_fav else &"heart",
			NeonPalette.NEON_PINK if is_fav else NeonPalette.UI_TEXT_DIM,
			8.0,
			1.0
		)
		hi.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fb.add_child(hi)
		fb.pressed.connect(fav_cb)
		b.add_child(fb)
	if pick_cb.is_valid():
		b.pressed.connect(pick_cb)
	return b
