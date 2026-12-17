package glossy

import "base:intrinsics"
import "core:c"
import "core:sys/posix"
import "core:terminal"
import "core:terminal/ansi"
// Terminal - remember the terminal before changes
Terminal :: struct {
	original: posix.termios,
	active:   bool,
	mouse:    bool,
	in_buf:   [256]u8,
	in_len:   int,
}

// Alternate screen (so that history is not rewriten)
ENTER_SCREEN ::
	ansi.CSI + ansi.DECASB_ENTER + ansi.CSI + ansi.DECTCEM_HIDE + ansi.CSI + ansi.DECAWM_OFF
EXIT_SCREEN ::
	ansi.CSI + ansi.DECAWM_ON + ansi.CSI + ansi.DECTCEM_SHOW + ansi.CSI + ansi.DECASB_EXIT

// Mouse reporting
MOUSE_ON :: "\e[?1000h\e[1006h"
MOUSE_OFF :: "\e[?1006l\e[1000l"

// -- signals

@(private = "file")
got_winch: bool
@(private = "file")
got_term: bool

@(private = "file")
on_signal :: proc "c" (sig: posix.Signal) {
	if sig == posix.Signal(posix.SIGWINCH) {
		intrinsics.atomic_store(&got_winch, true)
	} else {
		intrinsics.atomic_store(&got_term, true)
	}
}

@(private = "file")
install_handler :: proc(sig: c.int) {
	act: posix.sigaction_t
	act.sa_handler = on_signal

	_ = posix.sigaction(posix.Signal(sig), &act, nil)
}

// terminal_enter - enter terminal in raw mode
terminal_enter :: proc(t: ^Terminal, mouse := false) -> bool {
	if posix.tcgetattr(posix.STDIN_FILENO, &t.original) != .OK {
		return false
	}

	raw := t.original
	raw.c_iflag -= {.ICRNL, .IXON}
	raw.c_lflag -= {.ECHO, .ICANON, .ISIG, .IEXTEN}
	raw.c_cc[.VMIN] = 1
	raw.c_cc[.VTIME] = 0

	if posix.tcsetattr(posix.STDIN_FILENO, .TCSAFLUSH, &raw) != .OK {
		return false
	}
	t.active = true
	t.mouse = mouse

	install_handler(posix.SIGWINCH)
	install_handler(posix.SIGTERM)
	install_handler(posix.SIGHUP)

	write_all(ENTER_SCREEN)
	if mouse {
		write_all(MOUSE_ON)
	}

	return true
}

terminal_leave :: proc(t: ^Terminal) {
	if !t.active {return}
  

	if t.mouse {
		write_all(MOUSE_OFF)
	}
	write_all(EXIT_SCREEN)
	_ = posix.tcsetattr(posix.STDIN_FILENO, .TCSAFLUSH, &t.original)
	t.active = false
}

terminal_size :: proc() -> Size {
	w, h, ok := terminal.get_terminal_size()
	if !ok || w <= 0 || h <= 0 {
		return {80, 24}
	}

	return {w, h}
}

write_all :: proc(s: string) -> int {
	rest := transmute([]u8)s
	total := 0
	for len(rest) > 0 {
		n := posix.write(posix.STDOUT_FILENO, raw_data(rest), c.size_t(len(rest)))
		if n < 0 {
			if posix.errno() == .EINTR {
				continue
			}
			break
		}
		rest = rest[n:]
		total += int(n)
	}

	return total
}


