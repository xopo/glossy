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
	fd:       posix.FD,
	owns_fd:  bool,
	in_buf:   [256]u8,
	in_len:   int,
}

// Alternate screen (so that history is not rewriten)
ENTER_SCREEN ::
	ansi.CSI + ansi.DECASB_ENTER + ansi.CSI + ansi.DECTCEM_HIDE + ansi.CSI + ansi.DECAWM_OFF
EXIT_SCREEN ::
	ansi.CSI + ansi.DECAWM_ON + ansi.CSI + ansi.DECTCEM_SHOW + ansi.CSI + ansi.DECASB_EXIT
SUSPEND_KEEP_SCREEN :: "\e[H\e[2J" + ansi.CSI + ansi.DECAWM_ON + ansi.CSI + ansi.DECTCEM_SHOW
RESUME_KEEP_SCREEN :: ansi.CSI + ansi.DECTCEM_HIDE + ansi.CSI + ansi.DECAWM_OFF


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
	t.fd, t.owns_fd = open_tty()

	if posix.tcgetattr(t.fd, &t.original) != .OK || !set_raw(t) {
		return false
	}
	t.active = true
	t.mouse = mouse
	t.in_len = 0

	install_handler(posix.SIGWINCH)
	install_handler(posix.SIGTERM)
	install_handler(posix.SIGHUP)

	write_all(ENTER_SCREEN)
	if t.mouse {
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
	_ = posix.tcsetattr(t.fd, .TCSAFLUSH, &t.original)
	close_tty(t)
	t.active = false
}

terminal_suspend :: proc(t: ^Terminal, keep_screen := false) {
	if !t.active {
		return
	}

	if t.mouse {
		write_all(MOUSE_OFF)
	}

	write_all(SUSPEND_KEEP_SCREEN if keep_screen else EXIT_SCREEN)
	// flush all and write original
	_ = posix.tcsetattr(t.fd, .TCSAFLUSH, &t.original)
}

terminal_resume :: proc(t: ^Terminal, keep_screen := false) -> bool {
	if !t.active {
		return false
	}

	ok := set_raw(t)
	write_all(RESUME_KEEP_SCREEN if keep_screen else ENTER_SCREEN)
	if t.mouse {
		write_all(MOUSE_ON)
	}

	t.in_len = 0
	return ok
}

@(private = "file")
set_raw :: proc(t: ^Terminal) -> bool {
	raw := t.original
	raw.c_iflag -= {.ICRNL, .IXON}
	raw.c_lflag -= {.ECHO, .ICANON, .ISIG, .IEXTEN}
	raw.c_cc[.VMIN] = 1
	raw.c_cc[.VTIME] = 0

	return posix.tcsetattr(t.fd, .TCSAFLUSH, &raw) == .OK
}

// open_tty - opens terminal for keyboard input
@(private = "file")
open_tty :: proc() -> (fd: posix.FD, owned: bool) {
	for std in ([]posix.FD{posix.STDIN_FILENO, posix.STDOUT_FILENO, posix.STDERR_FILENO}) {
		if !posix.isatty(std) {
			continue
		}
		if name := posix.ttyname(std); name != nil {
			if fd = posix.open(name, {.RDWR, .CLOEXEC}); fd >= 0 {
				return fd, true
			}
		}
	}
	if fd = posix.open("/dev/tty", {.RDWR, .CLOEXEC}); fd >= 0 {
		return fd, true
	}

	return posix.STDERR_FILENO, false
}

@(private = "file")
close_tty :: proc(t: ^Terminal) {
	if t.owns_fd {
		posix.close(t.fd)
		t.owns_fd = false
	}

	t.fd = posix.STDERR_FILENO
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

pool_event :: proc(t: ^Terminal, timeout_ms: int) -> Event {
	for {
		if intrinsics.atomic_exchange(&got_winch, false) {
			return Resize_Event{terminal_size()}
		}

		if intrinsics.atomic_load(&got_term) {
			return Quit_Event{}
		}

		if t.in_len == 0 {
			switch wait_readable(t.fd, timeout_ms) {
			case .Timeout:
				return nil
			case .Interrupted:
				continue // a signal: loop back and look at the flags
			case .Closed:
				return Quit_Event{}
			case .Ready:
				if !fill(t) {
					return Quit_Event{}
				}
				if t.in_len == 0 {
					continue // read intrerrupted by a signal
				}
			}
		}

		ev, used, complete := decode(t.in_buf[:t.in_len])
		if !complete {
			if wait_readable(t.fd, 25) == .Ready && t.in_len < len(t.in_buf) {
				_ = fill(t)
				continue
			}
			ev, used, _ = decode(t.in_buf[:t.in_len], final = true)
		}

		copy(t.in_buf[:], t.in_buf[used:t.in_len])
		t.in_len -= used

		if ev != nil {
			return ev
		}
	}
}

@(private = "file")
Wait :: enum {
	Ready,
	Timeout,
	Interrupted,
	Closed,
}

@(private = "file")
wait_readable :: proc(fd: posix.FD, timeout_ms: int) -> Wait {
	fds := [1]posix.pollfd{{fd = posix.STDERR_FILENO, events = {.IN}}}
	n := posix.poll(raw_data(fds[:]), 1, c.int(timeout_ms))
	switch {
	case n < 0:
		return .Interrupted if posix.errno() == .EINTR else .Closed
	case n == 0:
		return .Timeout
	case .IN in fds[0].revents:
		return .Ready
	case fds[0].revents & {.HUP, .ERR, .NVAL} != {}:
		return .Closed
	}
	return .Ready
}

@(private = "file")
fill :: proc(t: ^Terminal) -> bool {
	room := t.in_buf[t.in_len:]
	if len(room) == 0 {
		return true
	}

	n := posix.read(t.fd, raw_data(room), c.size_t(len(room)))
	if n < 0 {
		return posix.errno() == .EINTR
	}

	if n == 0 {
		return false
	}

	t.in_len += int(n)

	return true
}
