package glossy

import "core:fmt"
import "core:testing"

@(test)
render_plain_text_is_unchanged :: proc(t: ^testing.T) {
	testing.expect_value(t, render({}, "hello"), "hello")
	testing.expect_value(t, render({}, "\e[31mWorld\e[0m"), "\e[31mWorld\e[0m")
}

@(test)
render_borders :: proc(t: ^testing.T) {
	testing.expect_value(
		t,
		render({border = .Normal}, "hi"),
		"┌──┐\n│hi│\n└──┘",
	)
	{
		testing.expect_value(
			t,
			render({border = .Rounded}, "hi"),
			"╭──╮\n│hi│\n╰──╯",
		)

	}

}

@(test)
render_partial_border_drop_corners :: proc(t: ^testing.T) {
	testing.expect_value(
		t,
		render({border = .Normal, border_off = {.Left, .Right}}, "hi"),
		"──\nhi\n──",
	)
	testing.expect_value(t, render({border = .Normal, border_off = ALL_SIDES}, "hello"), "hello")
}

@(test)
render_alignment_inside_a_width :: proc(t: ^testing.T) {
	testing.expect_value(t, render({width = 6, align_h = .Left}, "ab"), "ab    ")
	testing.expect_value(t, render({width = 6, align_h = .Center}, "ab"), "  ab  ")
	testing.expect_value(t, render({width = 6, align_h = .Right}, "ab"), "    ab")
}

@(test)
render_wraps_to_width :: proc(t: ^testing.T) {
	testing.expect_value(t, render({width = 5}, "aa bb cc"), "aa bb\ncc   ")
}

@(test)
render_pads_to_height :: proc(t: ^testing.T) {
	testing.expect_value(t, render({height = 2}, "a"), "a \n  ")
}

@(test)
test_join_horizontal :: proc(t: ^testing.T) {
	testing.expect_value(t, join_horizontal(.Top, "a\nb\nc", "x"), "ax\nb \nc ")
}
