import Foundation

func setEnvironment(_ name: String, _ value: String) {
	_ = _putenv_s(name, value)
}
