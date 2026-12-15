package term

import "core:bufio"
import "core:fmt"
import "core:io"
import "core:strings"

// Input is a line-oriented reader built on bufio.Scanner.
// The reader is borrowed; Input does not close it.
// Tests can inject bytes.buffer_to_stream(&buf) as the reader.
Input :: struct {
    reader:  io.Reader,
    scanner: bufio.Scanner,
}

// input_init binds `rdr` to `reader`. Returns false when reader is nil.
input_init :: proc(rdr: ^Input, reader: io.Reader) -> bool {
    if reader.procedure == nil {
        return false
    }
    rdr.reader = reader
    bufio.scanner_init(&rdr.scanner, reader)
    return true
}

// input_destroy frees the scanner's buffer and zeroes `rdr`.
input_destroy :: proc(rdr: ^Input) {
    bufio.scanner_destroy(&rdr.scanner)
    rdr^ = {}
}

// read_line reads one line, stripping the trailing newline and carriage return.
// On clean EOF it returns eof=true. On a real scanner error it returns err.
read_line :: proc(rdr: ^Input) -> (line: string, eof: bool, err: string) {
    if !bufio.scan(&rdr.scanner) {
        if rdr.scanner.done {
            return "", true, ""
        }
        scan_err := bufio.scanner_error(&rdr.scanner)
        if scan_err != nil {
            return "", false, fmt.tprintf("read error: %v", scan_err)
        }
        return "", true, ""
    }
    line = strings.clone(bufio.scanner_text(&rdr.scanner))
    return line, false, ""
}
