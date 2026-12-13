extends RefCounted
## Throwaway self-signed X.509 v3 certificates for the encrypted loopback
## fixture, built in memory at test time. Godot's generator cannot add a
## subjectAltName, and TLS verifies an IP host (127.0.0.1) only against an
## IP address entry, as the real QA harness leaf provides. Nothing is saved.

const SHA256_RSA := [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0B]
const COMMON_NAME := [0x55, 0x04, 0x03]
const SUBJECT_ALT_NAME := [0x55, 0x1D, 0x11]


## A certificate for key, named cn, valid for the IPv4 address ip (4 bytes).
static func make(key: CryptoKey, cn: String, ip: PackedByteArray) -> X509Certificate:
	var name := _tlv(0x30, _tlv(0x31, _tlv(0x30, _tlv(0x06, PackedByteArray(COMMON_NAME)) + _tlv(0x0C, cn.to_utf8_buffer()))))
	var algorithm := _tlv(0x30, _tlv(0x06, PackedByteArray(SHA256_RSA)) + PackedByteArray([0x05, 0x00]))
	var now := int(Time.get_unix_time_from_system())
	var validity := _tlv(0x30, _time(now - 3600) + _time(now + 86400))
	var alt := _tlv(0x30, _tlv(0x06, PackedByteArray(SUBJECT_ALT_NAME)) + _tlv(0x04, _tlv(0x30, _tlv(0x87, ip))))
	var serial := _tlv(0x02, PackedByteArray([0x01]) + Crypto.new().generate_random_bytes(8))
	var tbs := _tlv(0x30, PackedByteArray([0xA0, 0x03, 0x02, 0x01, 0x02]) + serial + algorithm + name + validity + name
			+ _public_key(key) + _tlv(0xA3, _tlv(0x30, alt)))
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(tbs)
	var signature := Crypto.new().sign(HashingContext.HASH_SHA256, digest.finish(), key)
	var der := _tlv(0x30, tbs + algorithm + _tlv(0x03, PackedByteArray([0x00]) + signature))
	var b64 := Marshalls.raw_to_base64(der)
	var pem := "-----BEGIN CERTIFICATE-----\n"
	for i in range(0, b64.length(), 64):
		pem += b64.substr(i, 64) + "\n"
	pem += "-----END CERTIFICATE-----\n"
	var cert := X509Certificate.new()
	return cert if cert.load_from_string(pem) == OK else null


static func _public_key(key: CryptoKey) -> PackedByteArray:
	var body := ""
	for line: String in key.save_to_string(true).split("\n", false):
		if not line.begins_with("-----"):
			body += line.strip_edges()
	return Marshalls.base64_to_raw(body)


static func _time(unix: int) -> PackedByteArray:
	var d := Time.get_datetime_dict_from_unix_time(unix)
	var text := "%02d%02d%02d%02d%02d%02dZ" % [d.year % 100, d.month, d.day, d.hour, d.minute, d.second]
	return _tlv(0x17, text.to_ascii_buffer())


static func _tlv(tag: int, value: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray([tag])
	var n := value.size()
	if n < 0x80:
		out.append(n)
	else:
		var length := PackedByteArray()
		while n > 0:
			length.insert(0, n & 0xFF)
			n >>= 8
		out.append(0x80 | length.size())
		out.append_array(length)
	out.append_array(value)
	return out
