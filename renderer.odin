package glossy

import "core:mem"
import "core:mem/virtual"
import "core:strings"

Renderer :: struct {
	arenas: [2]virtual.Arena,
	cur:    int,
	prev:   []string,
	size:   Size,
	dirty:  bool,
	out:    strings.Builder,
	bytes:  int,
}

SYNC_BEGIN :: "\e[?2026h"
SYNC_END :: "\e[?2026l"

renderer_init :: proc(r: ^Renderer, size: Size) -> (ok: bool) {
	for &a in r.arenas {
		a.flags += {.Single_Thread}
		if virtual.arena_init_growing(&a) != .None {
			renderer_destroy(r)
			return false
		}
	}
	r.out = strings.builder_make()
	r.size = size
	r.dirty = true

	return true
}

renderer_destroy :: proc(r: ^Renderer) {
	for &a in r.arenas {
		virtual.arena_destroy(&a)
	}

	strings.builder_destroy(&r.out)
}

// resize of the window
renderer_resize :: proc(r: ^Renderer, size: Size) {
	r.size = size
	r.dirty = true
}


// allocator, returns arena
renderer_begin :: proc(r: ^Renderer) -> mem.Allocator {
	virtual.arena_free_all(&r.arenas[r.cur])

	return virtual.arena_allocator(&r.arenas[r.cur])
}

// draws the view
renderer_end :: proc(r: ^Renderer, view: string) {
	lines := fit_to_screen(view, r.size, virtual.arena_allocator(&r.arenas[r.cur]))

	strings.builder_reset(&r.out)
	diff_frame(&r.out, r.prev, lines, r.dirty)

	r.bytes = strings.builder_len(r.out)
	if r.bytes > 0 {
		write_all(strings.to_string(r.out))
	}

	r.prev = lines
	r.dirty = false
	r.cur = 1 - r.cur
}

diff_frame :: proc(b: ^strings.Builder, prev, next: []string, full: bool) {
	strings.write_string(b, SYNC_BEGIN)
	start := strings.builder_len(b^)

	for line, row in next {
		if !full && row < len(prev) && prev[row] == line {
			continue
		}
		move_to(b, row)
		strings.write_string(b, line)
		strings.write_string(b, RESET)
	}

	if !full {
		// rows the previous frame had
		for row in len(next) ..< len(prev) {
			move_to(b, row)
			strings.write_string(b, "\e[2K")
		}
	}

	if strings.builder_len(b^) == start {
		strings.builder_reset(b) // nothing changed, nothing to write, reset
		return
	}

	strings.write_string(b, SYNC_END)
}

move_to :: proc(b: ^strings.Builder, row: int) {
	strings.write_string(b, "\e[")
	strings.write_int(b, row + 1)
	strings.write_string(b, ";1H")
}

// fit_to_screen - turns a view into exact size rows and collumns
fit_to_screen :: proc(view: string, size: Size, allocator: mem.Allocator) -> []string {
	lines := strings.split(view, "\n", allocator)
	rows := make([]string, max(size.height, 0), allocator)
	for &row, i in rows {
		row = fit_width(lines[i] if i < len(lines) else "", size.width, allocator)
	}

	return rows
}

// fit_width - truncate line to the width
fit_width :: proc(line: string, width: int, allocator: mem.Allocator) -> string {
	cut := truncate(line, width, allocator)
	gap := width - display_width_of_string(cut)
	if gap <= 0 {
		return cut
	}

	b := strings.builder_make(allocator)
	strings.write_string(&b, cut)
	strings.write_string(&b, RESET)
	write_space(&b, gap)

	return strings.to_string(b)
}
