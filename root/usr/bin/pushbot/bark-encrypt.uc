// SPDX-License-Identifier: Apache-2.0
import { open, stdin, stdout } from 'fs';
import { encrypt_bark } from './bark-gcm.uc';

// The key is the first line on stdin. The remaining bytes are the JSON payload.
const max_payload = 4096;
let input = stdin.read(32 + 1 + max_payload + 1) ?? '';
let end = index(input, '\n');
if (end != 16 && end != 24 && end != 32)
	exit(2);
let key = substr(input, 0, end);
for (let i = 0; i < end; i++) {
	let byte = ord(key, i);
	if (byte < 0x20 || byte > 0x7e)
		exit(2);
}
let payload = substr(input, end + 1);
if (!length(payload) || length(payload) > max_payload)
	exit(3);

// Bark reads the IV as UTF-8 text. Nine random bytes give exactly 12 Base64url characters.
let random = open('/dev/urandom', 'r');
if (!random)
	exit(1);
let entropy = random.read(9);
random.close();
if (length(entropy) != 9)
	exit(1);
let iv = replace(replace(b64enc(entropy), /\+/g, '-'), /\//g, '_');
let output = sprintf('{"ciphertext":"%s","iv":"%s"}\n', b64enc(encrypt_bark(key, iv, payload)), iv);
if (stdout.write(output) != length(output))
	exit(1);
