package glossy

import "core:fmt"
import "core:unicode/utf8"

main :: proc() {
	defer free_all(context.temp_allocator)

	fmt.println(paint("error", .Red, attrs = {.Bold}), paint("ok", .Green))
	fmt.println(paint("on blue", .White, .Blue), paint("orange", .Orange))

	bold := paint("1 bold text 0", .White, attrs = {.Bold})
	italic := paint("1 italic text 0", .White, attrs = {.Italic})
	underline := paint("1 underline fade 0", .White, attrs = {.Underline, .Dim})

	fmt.printfln("Bold- %s\nItal- %s\nFade -%s", bold, italic, underline)

	hiRed := paint("hi", .Red)
	hiIdx := skip_escape_index(hiRed, 0)
	fmt.printfln("for %s=%q index=%d", hiRed, hiRed, hiIdx)


	hiRedBlue := paint("hi", .Red, .Blue)
	hiIdx = skip_escape_index(hiRedBlue, 0)
	fmt.printfln("for %s=%q index=%d", hiRedBlue, hiRedBlue, hiIdx)

	// 2. skip_escape_index on CSI and OSC (BEL and ESC \)
	osc_bel := "\x1b]0;My Tab\x07after_osc_bel"
	osc_st := "\x1b]0;My Tab\x1bafter_osc_st"

	idx_bel := skip_escape_index(osc_bel, 0)
	idx_st := skip_escape_index(osc_st, 0)

	fmt.printf(
		"osc_bel -> next=%d char=%q rest=%q\n",
		idx_bel,
		osc_bel[idx_bel],
		osc_bel[idx_bel:],
	)
	fmt.printf("osc_st  -> next=%d char=%q rest=%q\n", idx_st, osc_st[idx_st], osc_st[idx_st:])

	// now that we have some strings, let's print them without escape thingy
	line := fmt.tprintf("hiRed : %s with ⭐️-the star", hiRed)

	fmt.printfln("the line before escape %q, width: %d", line, len(line))
	plain := strip_escapes(line)
	fmt.printfln("the line after escape %q, width: %d\n", plain, len(plain))

	list := []string{"café", "日本", "✅✨"}
	for l in list {
		fmt.printfln(
			"%s - len(s): %d, rune_count: %d, display_width: %d",
			l,
			len(l),
			utf8.rune_count(l),
			display_width_of_string(l),
		)
	}

	bx := box("this is my first entry", Border.Rounded, Color.White)
	bx1 := box("another one", Border.Thick)
	fmt.printfln("this should be a box with text: \n%s\n%s", bx, bx1)

}
