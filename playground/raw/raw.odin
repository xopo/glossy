package main

import "core:c"
import "core:fmt"
import "core:os"
import "core:sys/posix"

// declare libc
foreign import libc "system:c"

// and what we use from there
foreign libc {
	ioctl :: proc(fd: c.int, request: c.ulong, #c_vararg args: ..any) -> c.int ---
}

// this is the req for window size and depends on OS (macos is different)
when ODIN_OS == .Darwin {
	TIOCGWINSZ :: c.ulong(0x40087468)
} else {
	TIOCGWINSZ :: c.ulong(0x5413)
}

// get this from kernel directly
Win_Size :: struct {
	rows, cols, xpixel, ypixel: c.ushort,
}

main :: proc() {
	// remember the original terminal config
	original: posix.termios
	// use posix to make request and store
	if posix.tcgetattr(posix.STDIN_FILENO, &original) != .OK {
		fmt.eprintln("stdin is not a terminal")
		os.exit(1)
	}

	// switch to raw mode so we copy from original and modify only what is needed
	raw := original

	raw.c_iflag -= {.ICRNL, .IXON} //keep Enter as 13, frees ctrl+s / c+q
	raw.c_lflag -= {.ECHO, .ICANON, .ISIG, .IEXTEN}
	raw.c_cc[.VMIN] = 1 // read() returns after at least 1 byte
	raw.c_cc[.VTIME] = 0 // does not time out

	// set terminal to this new rules
	_ = posix.tcsetattr(posix.STDIN_FILENO, .TCSAFLUSH, &raw)

	// but defer setting back the original when it completes
	defer posix.tcsetattr(posix.STDIN_FILENO, .TCSAFLUSH, &original)

	ws: Win_Size
	if ioctl(c.int(posix.STDOUT_FILENO), TIOCGWINSZ, &ws) == 0 {
		fmt.printfln("window: %d columns x %d rows", ws.cols, ws.rows)
	}
	fmt.println("press keys (q quit). Try arrows, ctrl+c, alt+x, Esc, e")

	buf: [32]u8
	for {
		n := posix.read(posix.STDIN_FILENO, raw_data(buf[:]), len(buf))
		if n <= 0 {
			break
		}

		bytes := buf[:n]
		fmt.print("bytes:")
		for b in bytes {
			fmt.printf("%02x", b)
		}
		fmt.printfln(" %q", string(bytes))

		if len(bytes) == 1 && bytes[0] == 'q' {
			break
		}
	}
}
