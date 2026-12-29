import ucrt

/// Where long has 32 bits, the one of the system makes the highest number of all that are too large, which the server refuses.
func strtoul(_ text: UnsafePointer<CChar>, _ end: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>, _ base: Int32) -> UInt64 {
	strtoull(text, end, base)
}
