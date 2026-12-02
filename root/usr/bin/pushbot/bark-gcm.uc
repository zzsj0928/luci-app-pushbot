// SPDX-License-Identifier: Apache-2.0
// Copyright The Mbed TLS Contributors
// Adapted for ucode from Mbed TLS 3.6.8, library/aes.c and library/gcm.c.

const sbox = [
	0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
	0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
	0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
	0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
	0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
	0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
	0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
	0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
	0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
	0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
	0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
	0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
	0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
	0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
	0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
	0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16
];

const reduction4 = [
	0x0000, 0x1c20, 0x3840, 0x2460, 0x7080, 0x6ca0, 0x48c0, 0x54e0,
	0xe100, 0xfd20, 0xd940, 0xc560, 0x9180, 0x8da0, 0xa9c0, 0xb5e0
];

function load_le32(data, i) {
	return ord(data, i) | (ord(data, i + 1) << 8) |
	       (ord(data, i + 2) << 16) | (ord(data, i + 3) << 24);
}

function swap32(x) {
	return ((x & 255) << 24) | ((x & 0xff00) << 8) | ((x >> 8) & 0xff00) | (x >> 24);
}

function xtime(x) {
	return ((x << 1) & 255) ^ ((x & 128) ? 0x1b : 0);
}

function aes_setup(key) {
	let table = [[], [], [], []], keys = [];
	for (let i = 0; i < 256; i++) {
		let a = sbox[i], b = xtime(a);
		let word = b | (a << 8) | (a << 16) | ((a ^ b) << 24);
		for (let j = 0; j < 4; j++) {
			table[j][i] = word;
			word = ((word << 8) & 0xffffffff) | (word >> 24);
		}
	}

	for (let i = 0; i < length(key); i += 4)
		push(keys, load_le32(key, i));
	let nk = length(keys), total = 4 * (nk + 7), rcon = 1;
	for (let i = nk; i < total; i++) {
		let t = keys[i - 1], pos = i % nk;
		if (!pos || (nk == 8 && pos == 4)) {
			if (!pos)
				t = (t >> 8) | ((t & 255) << 24);
			t = sbox[t & 255] | (sbox[(t >> 8) & 255] << 8) |
			    (sbox[(t >> 16) & 255] << 16) | (sbox[t >> 24] << 24);
			if (!pos) {
				t ^= rcon;
				rcon = xtime(rcon);
			}
		}
		keys[i] = keys[i - nk] ^ t;
	}
	return { keys: keys, table: table };
}

// GCM uses big-endian words. Mbed TLS's AES round tables use little-endian words.
function aes_block(ctx, input) {
	let keys = ctx.keys, table = ctx.table, state = [], next = [];
	for (let i = 0; i < 4; i++)
		state[i] = swap32(input[i]) ^ keys[i];
	let last = length(keys) - 4;
	for (let k = 4; k < last; k += 4) {
		for (let i = 0; i < 4; i++)
			next[i] = keys[k + i] ^ table[0][state[i] & 255] ^
			          table[1][(state[(i + 1) & 3] >> 8) & 255] ^
			          table[2][(state[(i + 2) & 3] >> 16) & 255] ^
			          table[3][state[(i + 3) & 3] >> 24];
		let previous = state;
		state = next;
		next = previous;
	}
	for (let i = 0; i < 4; i++) {
		let word = keys[last + i] ^ sbox[state[i] & 255] ^
		           (sbox[(state[(i + 1) & 3] >> 8) & 255] << 8) ^
		           (sbox[(state[(i + 2) & 3] >> 16) & 255] << 16) ^
		           (sbox[state[(i + 3) & 3] >> 24] << 24);
		next[i] = swap32(word);
	}
	return next;
}

function ghash_table(h) {
	let table = [[0, 0, 0, 0]];
	table[8] = h;
	for (let i = 4; i; i >>= 1) {
		let p = table[i * 2];
		table[i] = [(p[0] >> 1) ^ ((p[3] & 1) ? 0xe1000000 : 0),
		            (p[1] >> 1) | ((p[0] & 1) << 31),
		            (p[2] >> 1) | ((p[1] & 1) << 31),
		            (p[3] >> 1) | ((p[2] & 1) << 31)];
	}
	for (let i = 2; i < 16; i <<= 1) {
		for (let j = 1; j < i; j++) {
			let a = table[i], b = table[j];
			table[i + j] = [a[0] ^ b[0], a[1] ^ b[1], a[2] ^ b[2], a[3] ^ b[3]];
		}
	}
	return table;
}

function ghash_block(x, table) {
	let a = 0, b = 0, c = 0, d = 0;
	for (let word = 3; word >= 0; word--) {
		for (let shift = 0; shift < 32; shift += 4) {
			let term = table[(x[word] >> shift) & 15];
			let high = reduction4[d & 15] << 16;
			d = ((d >> 4) | ((c & 15) << 28)) ^ term[3];
			c = ((c >> 4) | ((b & 15) << 28)) ^ term[2];
			b = ((b >> 4) | ((a & 15) << 28)) ^ term[1];
			a = (a >> 4) ^ high ^ term[0];
		}
	}
	return [a, b, c, d];
}

// Bark uses a 12-byte IV, empty additional authenticated data and a 16-byte tag.
export function encrypt_bark(key, iv, payload) {
	let ctx = aes_setup(key);
	let table = ghash_table(aes_block(ctx, [0, 0, 0, 0]));
	let counter = [swap32(load_le32(iv, 0)), swap32(load_le32(iv, 4)), swap32(load_le32(iv, 8)), 1];
	let mask = aes_block(ctx, counter), hash = [0, 0, 0, 0], chunks = [];
	for (let offset = 0; offset < length(payload); offset += 16) {
		counter[3]++;
		let stream = aes_block(ctx, counter), chunk = '';
		for (let i = 0; i < 16 && offset + i < length(payload); i++) {
			let pos = i >> 2, shift = 24 - (i & 3) * 8;
			let byte = ord(payload, offset + i) ^ ((stream[pos] >> shift) & 255);
			chunk += chr(byte);
			hash[pos] ^= byte << shift;
		}
		push(chunks, chunk);
		hash = ghash_block(hash, table);
	}
	// With empty AAD and a payload capped at 4096 bytes, only the last length word is nonzero.
	hash[3] ^= length(payload) * 8;
	hash = ghash_block(hash, table);
	let tag = '';
	for (let i = 0; i < 16; i++) {
		let pos = i >> 2;
		tag += chr(((hash[pos] ^ mask[pos]) >> (24 - (i & 3) * 8)) & 255);
	}
	push(chunks, tag);
	return join('', chunks);
};
