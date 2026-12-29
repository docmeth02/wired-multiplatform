import Foundation

func setEnvironment(_ name: String, _ value: String) {
	setenv(name, value, 1)
}
