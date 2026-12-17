package dfr

import "core:fmt"

main :: proc() {
	x := 10
	defer fmt.printfln("after set x to 10, call defer to print x and got: %d", x)
	x = 20

	for i in 0 ..< 3 {
		defer fmt.printfln("iter defer for i: %d", i)
		fmt.printfln("iter loop print i: %d", i)
	}
}
