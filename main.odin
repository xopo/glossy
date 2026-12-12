package main

import "core:fmt"

ESC :: "\e"
RED :: ESC + "[31m"
RESET :: ESC + "[0m"

main :: proc() {
	fmt.println(RED + "red" + RESET + " plain")
	fmt.println("\e[1;4mbold underlined\e[0m")
}
