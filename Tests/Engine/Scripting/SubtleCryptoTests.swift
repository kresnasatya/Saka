import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct SubtleCryptoTests {
    private static let setUp: String = """
        var s = crypto.subtle, KEY = '000102030405060708090a0b0c0d0e0f';
        function un(hex) { return Uint8Array.from(hex.match(/../g) || [], function (b) { return parseInt(b, 16); }); }
        function hex(b) { return Array.from(new Uint8Array(b), function (x) { return x.toString(16).padStart(2, '0'); }).join(''); }
        function t(text) { return new TextEncoder().encode(text); }
        function aes(name, uses, extra) { return s.importKey('raw', un(KEY), name, true, uses || ['encrypt', 'decrypt']); }
        function mac(hash, uses, ext) { return s.importKey('raw', t('key'), { name: 'HMAC', hash: hash }, ext !== false, uses || ['sign', 'verify']); }
        function err(p) { return Promise.resolve(p).then(function () { return 'none'; }, function (e) { return e.name; }); }
        var EC = { kty: 'EC', crv: 'P-256', x: 'f83OJ3D2xF1Bg8vub9tLe1gHMzV76e8Tus9uPHvRVEU', y: 'x_FEzRu9m36HLN_tue659LNpXW6pCyStikYjKIWI5a0', d: 'jpsQnnGQmL-YBIffH1136cspYG6-0iY7X1fCE9-E9LI' };
        var PUB = { kty: 'EC', crv: 'P-256', x: EC.x, y: EC.y }, DSA = { name: 'ECDSA', namedCurve: 'P-256' }, DH = { name: 'ECDH', namedCurve: 'P-256' }, SIG = { name: 'ECDSA', hash: 'SHA-256' };
        """

    // Web Cryptography Level 2 §32.3.1
    @Test func aDigestMatches() async throws {
        try await check([
            (" return hex(await s.digest('SHA-1', t('abc')))", "a9993e364706816aba3e25717850c26c9cd0d89d"),
            (" return hex(await s.digest({ name: 'sha-256' }, new Uint8Array(0)))", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
            (" return hex(await s.digest('SHA-384', t('abc').buffer)).slice(0, 16)", "cb00753f45a35e8b"),
            (" return hex(await s.digest('SHA-512', new DataView(t('xabcx').buffer, 1, 3))).slice(0, 16)", "ddaf35a193617aba"),
            (" return (await s.digest('SHA-256', new Uint8Array(3000000))).byteLength", "32"),
            (" return (await s.digest('SHA-256', t(''))) instanceof ArrayBuffer", "true"),
            ("var b = t('abc'), p = s.digest('SHA-1', b); b[0] = 0; return  hex(await p).slice(0, 8)", "a9993e36"),
        ])
    }

    // Web Cryptography Level 2 §31.6
    @Test func anHMACMatches() async throws {
        try await check([
            (" return hex(await s.sign('HMAC', await mac('SHA-256'), t('The quick brown fox jumps over the lazy dog')))", "f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8"),
            (" return hex(await s.sign('hmac', await mac('SHA-1'), t('')))", "f42bb0eeb018ebbd4597ae7213711ec60760843f"),
            (" return await s.verify('HMAC', await mac('SHA-1'), un('f42bb0eeb018ebbd4597ae7213711ec60760843f'), t(''))", "true"),
            (" return await s.verify('HMAC', await mac('SHA-1'), un('f42bb0eeb018ebbd4597ae7213711ec607608440'), t(''))", "false"),
            (" return await s.verify('HMAC', await mac('SHA-1'), un('f42b'), t(''))", "false"),
            ("var k = await s.generateKey({ name: 'HMAC', hash: 'SHA-512' }, true, ['sign']); return  [k.type, k.algorithm.length, k.algorithm.hash.name, (await s.exportKey('raw', k)).byteLength].join()", "secret,1024,SHA-512,128"),
            ("var j = await s.exportKey('jwk', await mac('SHA-256')); return  [j.kty, j.k, j.alg, j.key_ops.join('+'), j.ext].join()", "oct,a2V5,HS256,sign+verify,true"),
            ("var k = await s.importKey('jwk', { kty: 'oct', k: 'a2V5', alg: 'HS256' }, { name: 'HMAC', hash: 'SHA-256' }, true, ['sign']); return  hex(await s.exportKey('raw', k))", "6b6579"),
        ])
    }

    // Web Cryptography Level 2 §27.7, §28.4 and §29.4
    @Test func aCipherMatches() async throws {
        try await check([
            (" return hex(await s.encrypt({ name: 'AES-GCM', iv: new Uint8Array(12), additionalData: t('more') }, await aes('AES-GCM'), t('hello')))", "21b3eb3ff68f44f344c2d1e9f3bae869428bd84c6c"),
            (" return hex(await s.encrypt({ name: 'AES-GCM', iv: new Uint8Array(12), additionalData: t('more'), tagLength: 96 }, await aes('AES-GCM'), t('hello')))", "21b3eb3ff68f44f344c2d1e9f3bae86942"),
            (" return hex(await s.encrypt({ name: 'AES-GCM', iv: new Uint8Array(16), additionalData: t('more') }, await aes('AES-GCM'), t('hello')))", "6873179a84f8bb26934a61cf924e3bbd1586c2405f"),
            (" return hex(await s.decrypt({ name: 'AES-GCM', iv: new Uint8Array(12), additionalData: t('more') }, await aes('AES-GCM'), un('21b3eb3ff68f44f344c2d1e9f3bae869428bd84c6c')))", "68656c6c6f"),
            (" return hex(await s.decrypt({ name: 'AES-GCM', iv: new Uint8Array(12), additionalData: t('more'), tagLength: 96 }, await aes('AES-GCM'), un('21b3eb3ff68f44f344c2d1e9f3bae86942')))", "68656c6c6f"),
            (" return err(s.decrypt({ name: 'AES-GCM', iv: new Uint8Array(12), additionalData: t('more'), tagLength: 96 }, await aes('AES-GCM'), un('21b3eb3ff68f44f344c2d1e9f3bae86943')))", "OperationError"),
            (" return err(s.decrypt({ name: 'AES-GCM', iv: new Uint8Array(12) }, await aes('AES-GCM'), un('21b3eb3ff68f44f344c2d1e9f3bae869428bd84c6c')))", "OperationError"),
            (" return err(s.decrypt({ name: 'AES-GCM', iv: new Uint8Array(12) }, await aes('AES-GCM'), new Uint8Array(15)))", "OperationError"),
            (" return err(s.encrypt({ name: 'AES-GCM', iv: new Uint8Array(12), tagLength: 100 }, await aes('AES-GCM'), t('a')))", "OperationError"),
            (" return hex(await s.encrypt({ name: 'AES-CBC', iv: un(KEY) }, await aes('AES-CBC'), t('hello')))", "1dfe836df70e89310a970a31fa3351fd"),
            (" return hex(await s.encrypt({ name: 'AES-CBC', iv: un(KEY) }, await s.importKey('raw', un(KEY + KEY), 'AES-CBC', false, ['encrypt']), t('0123456789abcdef')))", "8b795e521a20843d286d4bd6a1c3e13512709fa159f7ee6b6aea4f839d808f03"),
            (" return hex(await s.decrypt({ name: 'AES-CBC', iv: un(KEY) }, await aes('AES-CBC'), un('1dfe836df70e89310a970a31fa3351fd')))", "68656c6c6f"),
            (" return err(s.decrypt({ name: 'AES-CBC', iv: un(KEY) }, await aes('AES-CBC'), un('1dfe836df70e89310a970a31fa3351fe')))", "OperationError"),
            (" return err(s.decrypt({ name: 'AES-CBC', iv: un(KEY) }, await aes('AES-CBC'), new Uint8Array(15)))", "OperationError"),
            (" return err(s.decrypt({ name: 'AES-CBC', iv: un(KEY) }, await aes('AES-CBC'), new Uint8Array(0)))", "OperationError"),
            (" return err(s.encrypt({ name: 'AES-CBC', iv: new Uint8Array(12) }, await aes('AES-CBC'), t('a')))", "OperationError"),
            (" return hex(await s.encrypt({ name: 'AES-CTR', counter: un('f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff'), length: 128 }, await aes('AES-CTR'), t('a'.repeat(40))))", "07c6a68955335029f630bf665277ccccd3e0b661d6ff5dccc5cc12da0ffd7e8bb310f3371d3a8afc"),
            (" return hex(await s.decrypt({ name: 'AES-CTR', counter: un('f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff'), length: 8 }, await aes('AES-CTR'), t('a'.repeat(40))))", "07c6a68955335029f630bf665277cccc17b18aaac6c25e90a2a383e0c8f7c2e9b4fc19df2b5e15f5"),
            (" return err(s.encrypt({ name: 'AES-CTR', counter: new Uint8Array(16), length: 1 }, await aes('AES-CTR'), new Uint8Array(33)))", "OperationError"),
            (" return (await s.encrypt({ name: 'AES-CTR', counter: new Uint8Array(16), length: 1 }, await aes('AES-CTR'), new Uint8Array(32))).byteLength", "32"),
            (" return err(s.encrypt({ name: 'AES-CTR', counter: new Uint8Array(16), length: 0 }, await aes('AES-CTR'), t('a')))", "OperationError"),
            ("var k = await s.generateKey({ name: 'AES-GCM', length: 256 }, true, ['encrypt', 'decrypt']), g = { name: 'AES-GCM', iv: new Uint8Array(12) }; return  hex(await s.decrypt(g, k, await s.encrypt(g, k, new Uint8Array(0)))) + k.algorithm.length", "256"),
            ("var j = await s.exportKey('jwk', await aes('AES-GCM')); return  [j.kty, j.k, j.alg, j.ext].join()", "oct,AAECAwQFBgcICQoLDA0ODw,A128GCM,true"),
        ])
    }

    // Web Cryptography Level 2 §33.4.1, §34.4.1 and §24.4.2
    @Test func bitsAreDerived() async throws {
        try await check([
            (" return hex(await s.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt: un('000102030405060708090a0b0c'), info: un('f0f1f2f3f4f5f6f7f8f9') }, await s.importKey('raw', new Uint8Array(22).fill(11), 'HKDF', false, ['deriveBits']), 336))", "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865"),
            (" return hex(await s.deriveBits({ name: 'HKDF', hash: 'SHA-1', salt: t(''), info: t('') }, await s.importKey('raw', t('k'), 'HKDF', false, ['deriveBits']), 160))", "5dbbea17f1ce8cb8b7e42d4b927cc0e7c1ae174f"),
            (" return err(s.deriveBits({ name: 'HKDF', hash: 'SHA-1', salt: t(''), info: t('') }, await s.importKey('raw', t('k'), 'HKDF', false, ['deriveBits']), 40808))", "OperationError"),
            (" return err(s.deriveBits({ name: 'HKDF', hash: 'SHA-1', salt: t(''), info: t('') }, await s.importKey('raw', t('k'), 'HKDF', false, ['deriveBits']), 9))", "OperationError"),
            (" return hex(await s.deriveBits({ name: 'PBKDF2', hash: 'SHA-1', salt: t('salt'), iterations: 2 }, await s.importKey('raw', t('password'), 'PBKDF2', false, ['deriveBits']), 160))", "ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957"),
            (" return hex(await s.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: t(''), iterations: 3 }, await s.importKey('raw', t(''), 'PBKDF2', false, ['deriveBits']), 128))", "b372796454d37ac042a195b62eeb7cfe"),
            (" return hex(await s.deriveBits({ name: 'PBKDF2', hash: 'SHA-512', salt: t('salt'), iterations: 1000 }, await s.importKey('raw', t('pass'), 'PBKDF2', false, ['deriveBits']), 64))", "be9f9b741fdb9997"),
            (" return err(s.deriveBits({ name: 'PBKDF2', hash: 'SHA-1', salt: t(''), iterations: 0 }, await s.importKey('raw', t('a'), 'PBKDF2', false, ['deriveBits']), 160))", "OperationError"),
            (" return err(s.deriveBits({ name: 'PBKDF2', hash: 'SHA-1', salt: t(''), iterations: 1 }, await s.importKey('raw', t('a'), 'PBKDF2', false, ['deriveBits']), null))", "OperationError"),
            ("var k = await s.deriveKey({ name: 'PBKDF2', hash: 'SHA-256', salt: t('salt'), iterations: 10 }, await s.importKey('raw', t('a'), 'PBKDF2', false, ['deriveKey']), { name: 'AES-GCM', length: 256 }, false, ['encrypt']); return  [k.type, k.algorithm.name, k.algorithm.length, k.extractable, k.usages].join()", "secret,AES-GCM,256,false,encrypt"),
            ("var a = await s.generateKey(DH, false, ['deriveBits']), b = await s.generateKey(DH, false, ['deriveBits']); var one = hex(await s.deriveBits({ name: 'ECDH', public: b.publicKey }, a.privateKey, 256)), two = hex(await s.deriveBits({ name: 'ECDH', public: a.publicKey }, b.privateKey, null)); return  [one === two, one.length, one !== '0'.repeat(64)].join()", "true,64,true"),
            ("var k = await s.importKey('jwk', EC, DH, false, ['deriveBits']), p = await s.importKey('jwk', PUB, DH, true, []); return  hex(await s.deriveBits({ name: 'ECDH', public: p }, k, 256))", "09b43c4932a799d8cc38947c67d90e46c9e87f63d3190c6ad0170fbfe63f9e44"),
            ("var k = await s.importKey('jwk', EC, DH, false, ['deriveBits']), p = await s.importKey('jwk', PUB, DH, true, []); return  err(s.deriveBits({ name: 'ECDH', public: p }, k, 264))", "OperationError"),
            ("var k = await s.importKey('jwk', EC, DH, false, ['deriveBits']); return  err(s.deriveBits({ name: 'ECDH', public: k }, k, 256))", "InvalidAccessError"),
        ])
    }

    // Web Cryptography Level 2 §23.7
    @Test func aSignatureIsMadeAndChecked() async throws {
        try await check([
            (" return await s.verify({ name: 'ECDSA', hash: 'SHA-512' }, await s.importKey('spki', un('3059301306072a8648ce3d020106082a8648ce3d030107034200049312d57a8b5cc73f0c014ac07e34312e8c222b456ea0b17333658ca6f16bfff64dbd7d184456a867ecfbaed8adfae9054862b0aa2c8676e2308e19ac2f216975'), { name: 'ECDSA', namedCurve: 'P-256' }, true, ['verify']), un('bf6a8a3c86674d9f69f103f4ef98fdf25cff6a8c3f1270c277a365444f57219ca833b2cdd5186cb6443902052aaf8840035c444208b0fa65f677e20f60f396d3'), t('text'))", "true"),
            (" return await s.verify({ name: 'ECDSA', hash: 'SHA-512' }, await s.importKey('raw', un('049312d57a8b5cc73f0c014ac07e34312e8c222b456ea0b17333658ca6f16bfff64dbd7d184456a867ecfbaed8adfae9054862b0aa2c8676e2308e19ac2f216975'), { name: 'ECDSA', namedCurve: 'P-256' }, true, ['verify']), un('bf6a8a3c86674d9f69f103f4ef98fdf25cff6a8c3f1270c277a365444f57219ca833b2cdd5186cb6443902052aaf8840035c444208b0fa65f677e20f60f396d3'), t('Text'))", "false"),
            ("var k = await s.importKey('pkcs8', un('308187020100301306072a8648ce3d020106082a8648ce3d030107046d306b0201010420fa899d07b5bf2d737ffe0a88222d0cbc6640e96c65fd2e31c0b96184946a4b0ba144034200049312d57a8b5cc73f0c014ac07e34312e8c222b456ea0b17333658ca6f16bfff64dbd7d184456a867ecfbaed8adfae9054862b0aa2c8676e2308e19ac2f216975'), { name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign']); return  await s.verify({ name: 'ECDSA', hash: 'SHA-512' }, await s.importKey('spki', un('3059301306072a8648ce3d020106082a8648ce3d030107034200049312d57a8b5cc73f0c014ac07e34312e8c222b456ea0b17333658ca6f16bfff64dbd7d184456a867ecfbaed8adfae9054862b0aa2c8676e2308e19ac2f216975'), { name: 'ECDSA', namedCurve: 'P-256' }, true, ['verify']), await s.sign({ name: 'ECDSA', hash: 'SHA-512' }, k, t('text')), t('text'))", "true"),
            ("var k = await s.importKey('spki', un('3059301306072a8648ce3d020106082a8648ce3d030107034200049312d57a8b5cc73f0c014ac07e34312e8c222b456ea0b17333658ca6f16bfff64dbd7d184456a867ecfbaed8adfae9054862b0aa2c8676e2308e19ac2f216975'), { name: 'ECDSA', namedCurve: 'P-256' }, true, []); return  [hex(await s.exportKey('raw', k)) === '049312d57a8b5cc73f0c014ac07e34312e8c222b456ea0b17333658ca6f16bfff64dbd7d184456a867ecfbaed8adfae9054862b0aa2c8676e2308e19ac2f216975', hex(await s.exportKey('spki', k)) === '3059301306072a8648ce3d020106082a8648ce3d030107034200049312d57a8b5cc73f0c014ac07e34312e8c222b456ea0b17333658ca6f16bfff64dbd7d184456a867ecfbaed8adfae9054862b0aa2c8676e2308e19ac2f216975'].join()", "true,true"),
            (" return hex(await s.exportKey('pkcs8', await s.importKey('pkcs8', un('308187020100301306072a8648ce3d020106082a8648ce3d030107046d306b0201010420fa899d07b5bf2d737ffe0a88222d0cbc6640e96c65fd2e31c0b96184946a4b0ba144034200049312d57a8b5cc73f0c014ac07e34312e8c222b456ea0b17333658ca6f16bfff64dbd7d184456a867ecfbaed8adfae9054862b0aa2c8676e2308e19ac2f216975'), { name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign']))) === '308187020100301306072a8648ce3d020106082a8648ce3d030107046d306b0201010420fa899d07b5bf2d737ffe0a88222d0cbc6640e96c65fd2e31c0b96184946a4b0ba144034200049312d57a8b5cc73f0c014ac07e34312e8c222b456ea0b17333658ca6f16bfff64dbd7d184456a867ecfbaed8adfae9054862b0aa2c8676e2308e19ac2f216975'", "true"),
            (" return await s.verify({ name: 'ECDSA', hash: 'SHA-512' }, await s.importKey('spki', un('3076301006072a8648ce3d020106052b810400220362000443b8c3cfe51030f86fa099d4b9e4dc920a441d0bd4de84837fa048f94346e7a130fd7bd0c647882aeb6b349c338a216cc516cf342ddf24fbaf90e2cfce2b85cc1d149b18155a9c653d51b800919f381c4c7eb3a3af90bf6cc905a61221f07bb4'), { name: 'ECDSA', namedCurve: 'P-384' }, true, ['verify']), un('f1f70f35edbfe1f052ee257dc8a83e46ffc6db156b08f34eb7250fc85c97e7f12ed1bbc40e363e8e7df73bcbbfaa3bafdf03a99eaede4e3bb77043ef9187d69ca18a124382a1eb451ad5fcfda3f89c34cc3ba48ccee619958cd9c25dac8f5845'), t('text'))", "true"),
            (" return await s.verify({ name: 'ECDSA', hash: 'SHA-512' }, await s.importKey('raw', un('0443b8c3cfe51030f86fa099d4b9e4dc920a441d0bd4de84837fa048f94346e7a130fd7bd0c647882aeb6b349c338a216cc516cf342ddf24fbaf90e2cfce2b85cc1d149b18155a9c653d51b800919f381c4c7eb3a3af90bf6cc905a61221f07bb4'), { name: 'ECDSA', namedCurve: 'P-384' }, true, ['verify']), un('f1f70f35edbfe1f052ee257dc8a83e46ffc6db156b08f34eb7250fc85c97e7f12ed1bbc40e363e8e7df73bcbbfaa3bafdf03a99eaede4e3bb77043ef9187d69ca18a124382a1eb451ad5fcfda3f89c34cc3ba48ccee619958cd9c25dac8f5845'), t('Text'))", "false"),
            ("var k = await s.importKey('pkcs8', un('3081b6020100301006072a8648ce3d020106052b8104002204819e30819b0201010430cdfbe6fd07756ef881004b1d696dc002d0a047314ece69d7ca8ba80d79d0cef3c7b4e56a4dd9e0c763babce525663707a1640362000443b8c3cfe51030f86fa099d4b9e4dc920a441d0bd4de84837fa048f94346e7a130fd7bd0c647882aeb6b349c338a216cc516cf342ddf24fbaf90e2cfce2b85cc1d149b18155a9c653d51b800919f381c4c7eb3a3af90bf6cc905a61221f07bb4'), { name: 'ECDSA', namedCurve: 'P-384' }, true, ['sign']); return  await s.verify({ name: 'ECDSA', hash: 'SHA-512' }, await s.importKey('spki', un('3076301006072a8648ce3d020106052b810400220362000443b8c3cfe51030f86fa099d4b9e4dc920a441d0bd4de84837fa048f94346e7a130fd7bd0c647882aeb6b349c338a216cc516cf342ddf24fbaf90e2cfce2b85cc1d149b18155a9c653d51b800919f381c4c7eb3a3af90bf6cc905a61221f07bb4'), { name: 'ECDSA', namedCurve: 'P-384' }, true, ['verify']), await s.sign({ name: 'ECDSA', hash: 'SHA-512' }, k, t('text')), t('text'))", "true"),
            ("var k = await s.importKey('spki', un('3076301006072a8648ce3d020106052b810400220362000443b8c3cfe51030f86fa099d4b9e4dc920a441d0bd4de84837fa048f94346e7a130fd7bd0c647882aeb6b349c338a216cc516cf342ddf24fbaf90e2cfce2b85cc1d149b18155a9c653d51b800919f381c4c7eb3a3af90bf6cc905a61221f07bb4'), { name: 'ECDSA', namedCurve: 'P-384' }, true, []); return  [hex(await s.exportKey('raw', k)) === '0443b8c3cfe51030f86fa099d4b9e4dc920a441d0bd4de84837fa048f94346e7a130fd7bd0c647882aeb6b349c338a216cc516cf342ddf24fbaf90e2cfce2b85cc1d149b18155a9c653d51b800919f381c4c7eb3a3af90bf6cc905a61221f07bb4', hex(await s.exportKey('spki', k)) === '3076301006072a8648ce3d020106052b810400220362000443b8c3cfe51030f86fa099d4b9e4dc920a441d0bd4de84837fa048f94346e7a130fd7bd0c647882aeb6b349c338a216cc516cf342ddf24fbaf90e2cfce2b85cc1d149b18155a9c653d51b800919f381c4c7eb3a3af90bf6cc905a61221f07bb4'].join()", "true,true"),
            (" return hex(await s.exportKey('pkcs8', await s.importKey('pkcs8', un('3081b6020100301006072a8648ce3d020106052b8104002204819e30819b0201010430cdfbe6fd07756ef881004b1d696dc002d0a047314ece69d7ca8ba80d79d0cef3c7b4e56a4dd9e0c763babce525663707a1640362000443b8c3cfe51030f86fa099d4b9e4dc920a441d0bd4de84837fa048f94346e7a130fd7bd0c647882aeb6b349c338a216cc516cf342ddf24fbaf90e2cfce2b85cc1d149b18155a9c653d51b800919f381c4c7eb3a3af90bf6cc905a61221f07bb4'), { name: 'ECDSA', namedCurve: 'P-384' }, true, ['sign']))) === '3081b6020100301006072a8648ce3d020106052b8104002204819e30819b0201010430cdfbe6fd07756ef881004b1d696dc002d0a047314ece69d7ca8ba80d79d0cef3c7b4e56a4dd9e0c763babce525663707a1640362000443b8c3cfe51030f86fa099d4b9e4dc920a441d0bd4de84837fa048f94346e7a130fd7bd0c647882aeb6b349c338a216cc516cf342ddf24fbaf90e2cfce2b85cc1d149b18155a9c653d51b800919f381c4c7eb3a3af90bf6cc905a61221f07bb4'", "true"),
            (" return await s.verify({ name: 'ECDSA', hash: 'SHA-512' }, await s.importKey('spki', un('30819b301006072a8648ce3d020106052b81040023038186000401b547f2c79a8d2a94d1c30dae068f692368e77a00f6265433135b2bc17e2334ed94d9b59505fa51b5e7bfefcf1c6b2c246bc229259c9114a4a253c2865bdf9aa3f20037ec8ed75587edc879b1e3d5377bd99af34e55bef91671178357a208d12389b80901e3818574cf5a45bd818ae1a044da00918533dbbb789d8463e7b0ea7bbbce25'), { name: 'ECDSA', namedCurve: 'P-521' }, true, ['verify']), un('01dff0a9785d030f9b6bff72ff311460eed8f7cae36946590d42c820803e970c04f8e4ef8a486c990c4b4ed5ad7735c69ec1ef5ee4d5f3fa714dfe4b9beeb8f7d1c500d4b54720b456acc635ef9214d800e2015a79e2914ed0b8aaecf9a621c9a4c6461c11f4612bb1fad29d1d2d82cae60d055755d88508c33eb62dc4732e97b3beadeb'), t('text'))", "true"),
            (" return await s.verify({ name: 'ECDSA', hash: 'SHA-512' }, await s.importKey('raw', un('0401b547f2c79a8d2a94d1c30dae068f692368e77a00f6265433135b2bc17e2334ed94d9b59505fa51b5e7bfefcf1c6b2c246bc229259c9114a4a253c2865bdf9aa3f20037ec8ed75587edc879b1e3d5377bd99af34e55bef91671178357a208d12389b80901e3818574cf5a45bd818ae1a044da00918533dbbb789d8463e7b0ea7bbbce25'), { name: 'ECDSA', namedCurve: 'P-521' }, true, ['verify']), un('01dff0a9785d030f9b6bff72ff311460eed8f7cae36946590d42c820803e970c04f8e4ef8a486c990c4b4ed5ad7735c69ec1ef5ee4d5f3fa714dfe4b9beeb8f7d1c500d4b54720b456acc635ef9214d800e2015a79e2914ed0b8aaecf9a621c9a4c6461c11f4612bb1fad29d1d2d82cae60d055755d88508c33eb62dc4732e97b3beadeb'), t('Text'))", "false"),
            ("var k = await s.importKey('pkcs8', un('3081ee020100301006072a8648ce3d020106052b810400230481d63081d3020101044200a64a888efbfe948113fa192029bfee64ba3d808e0741e29a5d08f3d223daebc69df5b0e00ad67928b841ed30df998caebc08cfd70a17ff8648bbeb17b56f9cbab2a18189038186000401b547f2c79a8d2a94d1c30dae068f692368e77a00f6265433135b2bc17e2334ed94d9b59505fa51b5e7bfefcf1c6b2c246bc229259c9114a4a253c2865bdf9aa3f20037ec8ed75587edc879b1e3d5377bd99af34e55bef91671178357a208d12389b80901e3818574cf5a45bd818ae1a044da00918533dbbb789d8463e7b0ea7bbbce25'), { name: 'ECDSA', namedCurve: 'P-521' }, true, ['sign']); return  await s.verify({ name: 'ECDSA', hash: 'SHA-512' }, await s.importKey('spki', un('30819b301006072a8648ce3d020106052b81040023038186000401b547f2c79a8d2a94d1c30dae068f692368e77a00f6265433135b2bc17e2334ed94d9b59505fa51b5e7bfefcf1c6b2c246bc229259c9114a4a253c2865bdf9aa3f20037ec8ed75587edc879b1e3d5377bd99af34e55bef91671178357a208d12389b80901e3818574cf5a45bd818ae1a044da00918533dbbb789d8463e7b0ea7bbbce25'), { name: 'ECDSA', namedCurve: 'P-521' }, true, ['verify']), await s.sign({ name: 'ECDSA', hash: 'SHA-512' }, k, t('text')), t('text'))", "true"),
            ("var k = await s.importKey('spki', un('30819b301006072a8648ce3d020106052b81040023038186000401b547f2c79a8d2a94d1c30dae068f692368e77a00f6265433135b2bc17e2334ed94d9b59505fa51b5e7bfefcf1c6b2c246bc229259c9114a4a253c2865bdf9aa3f20037ec8ed75587edc879b1e3d5377bd99af34e55bef91671178357a208d12389b80901e3818574cf5a45bd818ae1a044da00918533dbbb789d8463e7b0ea7bbbce25'), { name: 'ECDSA', namedCurve: 'P-521' }, true, []); return  [hex(await s.exportKey('raw', k)) === '0401b547f2c79a8d2a94d1c30dae068f692368e77a00f6265433135b2bc17e2334ed94d9b59505fa51b5e7bfefcf1c6b2c246bc229259c9114a4a253c2865bdf9aa3f20037ec8ed75587edc879b1e3d5377bd99af34e55bef91671178357a208d12389b80901e3818574cf5a45bd818ae1a044da00918533dbbb789d8463e7b0ea7bbbce25', hex(await s.exportKey('spki', k)) === '30819b301006072a8648ce3d020106052b81040023038186000401b547f2c79a8d2a94d1c30dae068f692368e77a00f6265433135b2bc17e2334ed94d9b59505fa51b5e7bfefcf1c6b2c246bc229259c9114a4a253c2865bdf9aa3f20037ec8ed75587edc879b1e3d5377bd99af34e55bef91671178357a208d12389b80901e3818574cf5a45bd818ae1a044da00918533dbbb789d8463e7b0ea7bbbce25'].join()", "true,true"),
            (" return hex(await s.exportKey('pkcs8', await s.importKey('pkcs8', un('3081ee020100301006072a8648ce3d020106052b810400230481d63081d3020101044200a64a888efbfe948113fa192029bfee64ba3d808e0741e29a5d08f3d223daebc69df5b0e00ad67928b841ed30df998caebc08cfd70a17ff8648bbeb17b56f9cbab2a18189038186000401b547f2c79a8d2a94d1c30dae068f692368e77a00f6265433135b2bc17e2334ed94d9b59505fa51b5e7bfefcf1c6b2c246bc229259c9114a4a253c2865bdf9aa3f20037ec8ed75587edc879b1e3d5377bd99af34e55bef91671178357a208d12389b80901e3818574cf5a45bd818ae1a044da00918533dbbb789d8463e7b0ea7bbbce25'), { name: 'ECDSA', namedCurve: 'P-521' }, true, ['sign']))) === '3081ee020100301006072a8648ce3d020106052b810400230481d63081d3020101044200a64a888efbfe948113fa192029bfee64ba3d808e0741e29a5d08f3d223daebc69df5b0e00ad67928b841ed30df998caebc08cfd70a17ff8648bbeb17b56f9cbab2a18189038186000401b547f2c79a8d2a94d1c30dae068f692368e77a00f6265433135b2bc17e2334ed94d9b59505fa51b5e7bfefcf1c6b2c246bc229259c9114a4a253c2865bdf9aa3f20037ec8ed75587edc879b1e3d5377bd99af34e55bef91671178357a208d12389b80901e3818574cf5a45bd818ae1a044da00918533dbbb789d8463e7b0ea7bbbce25'", "true"),
            (" return await s.verify(SIG, await s.importKey('jwk', PUB, DSA, true, ['verify']), await s.sign(SIG, await s.importKey('jwk', EC, DSA, false, ['sign']), t('text')), t('text'))", "true"),
            (" return (await s.sign(SIG, await s.importKey('jwk', EC, DSA, false, ['sign']), t('text'))).byteLength", "64"),
            (" return await s.verify(SIG, await s.importKey('jwk', PUB, DSA, true, ['verify']), new Uint8Array(3), t('text'))", "false"),
            (" return await s.verify(SIG, await s.importKey('jwk', PUB, DSA, true, ['verify']), new Uint8Array(64), t('text'))", "false"),
            ("var j = await s.exportKey('jwk', await s.importKey('jwk', EC, DSA, true, ['sign'])); return  [j.kty, j.crv, j.x === EC.x, j.y === EC.y, j.d === EC.d, j.key_ops, j.ext].join()", "EC,P-256,true,true,true,sign,true"),
            ("var p = await s.generateKey(DSA, false, ['sign', 'verify']); return  [p.publicKey.type, p.publicKey.extractable, p.publicKey.usages, p.privateKey.type, p.privateKey.extractable, p.privateKey.usages, p.privateKey.algorithm.namedCurve].join()", "public,true,verify,private,false,sign,P-256"),
        ])
    }

    // Web Cryptography Level 2 §14.3 and §18.4.4
    @Test func aWrongUseIsRefused() async throws {
        try await check([
            (" return err(s.digest('MD5', t('')))", "NotSupportedError"),
            (" return err(s.digest({}, t('')))", "TypeError"),
            (" return err(s.digest('SHA-1', 'text'))", "TypeError"),
            (" return err(s.digest('SHA-1'))", "TypeError"),
            (" return err(s.encrypt({ name: 'AES-GCM' }, await aes('AES-GCM'), t('')))", "TypeError"),
            (" return err(s.encrypt({ name: 'AES-GCM', iv: t('') }, {}, t('')))", "TypeError"),
            (" return err(s.encrypt({ name: 'AES-GCM', iv: new Uint8Array(12) }, await aes('AES-GCM', ['decrypt']), t('')))", "InvalidAccessError"),
            (" return err(s.encrypt({ name: 'AES-GCM', iv: new Uint8Array(12) }, await aes('AES-CBC'), t('')))", "InvalidAccessError"),
            (" return err(s.sign('HMAC', await mac('SHA-1', ['verify']), t('')))", "InvalidAccessError"),
            (" return err(s.exportKey('raw', await mac('SHA-1', ['sign'], false)))", "InvalidAccessError"),
            (" return err(s.importKey('raw', new Uint8Array(15), 'AES-GCM', true, ['encrypt']))", "DataError"),
            (" return err(s.importKey('raw', new Uint8Array(16), 'AES-GCM', true, []))", "SyntaxError"),
            (" return err(s.importKey('raw', new Uint8Array(16), 'AES-GCM', true, ['sign']))", "SyntaxError"),
            (" return err(s.importKey('raw', new Uint8Array(16), 'AES-GCM', true, ['fly']))", "TypeError"),
            (" return err(s.importKey('text', new Uint8Array(16), 'AES-GCM', true, ['encrypt']))", "TypeError"),
            (" return err(s.importKey('raw', new Uint8Array(0), { name: 'HMAC', hash: 'SHA-1' }, true, ['sign']))", "DataError"),
            (" return err(s.importKey('raw', t('a'), 'HKDF', true, ['deriveBits']))", "SyntaxError"),
            (" return err(s.importKey('jwk', { kty: 'oct', k: 'a2V5', alg: 'HS1' }, { name: 'HMAC', hash: 'SHA-256' }, true, ['sign']))", "DataError"),
            (" return err(s.importKey('jwk', { kty: 'oct', k: 'a2V5', ext: false }, { name: 'HMAC', hash: 'SHA-256' }, true, ['sign']))", "DataError"),
            (" return err(s.importKey('jwk', { kty: 'oct', k: 'a2V5', key_ops: ['verify'] }, { name: 'HMAC', hash: 'SHA-256' }, true, ['sign']))", "DataError"),
            (" return err(s.importKey('jwk', t('a'), { name: 'HMAC', hash: 'SHA-256' }, true, ['sign']))", "TypeError"),
            (" return err(s.importKey('raw', new Uint8Array(65).fill(4), DSA, true, ['verify']))", "DataError"),
            (" return err(s.importKey('spki', new Uint8Array(9), DSA, true, ['verify']))", "DataError"),
            (" return err(s.importKey('pkcs8', new Uint8Array(9), DSA, true, ['sign']))", "DataError"),
            (" return err(s.importKey('jwk', Object.assign({}, EC, { x: PUB.y, y: PUB.x }), DSA, true, ['sign']))", "DataError"),
            (" return err(s.importKey('jwk', Object.assign({}, PUB, { crv: 'P-384' }), DSA, true, ['verify']))", "DataError"),
            (" return err(s.importKey('jwk', PUB, DSA, true, ['sign']))", "SyntaxError"),
            (" return err(s.generateKey({ name: 'AES-GCM', length: 100 }, true, ['encrypt']))", "OperationError"),
            (" return err(s.generateKey({ name: 'AES-GCM', length: 128 }, true, []))", "SyntaxError"),
            (" return err(s.generateKey({ name: 'AES-GCM', length: 128 }, true, 'sign'))", "TypeError"),
            (" return err(s.generateKey({ name: 'ECDSA', namedCurve: 'P-1' }, true, ['sign']))", "NotSupportedError"),
            (" return err(s.generateKey(DSA, true, ['verify']))", "SyntaxError"),
            (" return err(s.generateKey(DSA, true, ['encrypt']))", "SyntaxError"),
            (" return err(SubtleCrypto.prototype.digest.call({}, 'SHA-1', t('')))", "TypeError"),
            ("try { new SubtleCrypto(); } catch (e) { return e.name; }", "TypeError"),
            ("try { new CryptoKey(); } catch (e) { return e.name; }", "TypeError"),
            (" return [s instanceof SubtleCrypto, s === crypto.subtle, String(s), String(await aes('AES-GCM')), isSecureContext].join()", "true,true,[object SubtleCrypto],[object CryptoKey],true"),
        ])
    }

    // Web Cryptography Level 2 §14.3.11 and §14.3.12
    @Test func aKeyIsWrapped() async throws {
        try await check([
            ("var g = { name: 'AES-GCM', iv: new Uint8Array(12) }, w = await aes('AES-GCM', ['wrapKey', 'unwrapKey']); var b = await s.wrapKey('raw', await mac('SHA-1'), w, g); return  hex(await s.exportKey('raw', await s.unwrapKey('raw', b, w, g, { name: 'HMAC', hash: 'SHA-1' }, true, ['sign'])))", "6b6579"),
            ("var g = { name: 'AES-CBC', iv: new Uint8Array(16) }, w = await aes('AES-CBC', ['wrapKey', 'unwrapKey']); var b = await s.wrapKey('jwk', await s.importKey('jwk', EC, DSA, true, ['sign']), w, g); return  (await s.exportKey('jwk', await s.unwrapKey('jwk', b, w, g, DSA, true, ['sign']))).d === EC.d", "true"),
            ("var g = { name: 'AES-GCM', iv: new Uint8Array(12) }, w = await aes('AES-GCM', ['wrapKey']); return  err(s.wrapKey('raw', await mac('SHA-1', ['sign'], false), w, g))", "InvalidAccessError"),
            ("var g = { name: 'AES-GCM', iv: new Uint8Array(12) }, w = await aes('AES-GCM', ['encrypt', 'unwrapKey']); return  err(s.unwrapKey('jwk', await s.encrypt(g, w, t('no')), w, g, 'AES-GCM', true, ['encrypt']))", "DataError"),
        ])
    }

    // MARK: - Where it is

    // HTML §8.1.3.5 "secure contexts"
    @Test(arguments: [
        ("https://a.example/", true), ("http://a.example/", false), ("http://localhost:8080/", true), ("http://a.localhost/", true), ("http://127.0.0.1/", true), ("http://127.1.2.3/", true),
        ("http://127.0.0.1.example/", false), ("http://[::1]/", true), ("file:///tmp/a.html", true),
    ])
    func onlyASafePageHasIt(address: String, expected: Bool) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        page.frame.setURL(WebURL(address))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        #expect(page.frame.js.evaluate("[isSecureContext, 'subtle' in crypto, typeof crypto.randomUUID].join()") == "\(expected),\(expected),function")
        withExtendedLifetime(page, {})
    }

    // Replaces what the scripts of the browser could pass key bytes through, and looks for the bytes of KEY.
    private static let spy: String = """
        var seen = [], busy = false, secret = Array.from(un(KEY)).join(), texts = ['AAECAwQFBgcICQoLDA0ODw', String.fromCharCode.apply(null, un(KEY))];
        function look(value, depth, where) {
          if (typeof value === 'string') { if (texts.some(function (x) { return value.indexOf(x) !== -1; })) seen.push(where); return; }
          if (value === null || typeof value !== 'object') return;
          if (value instanceof ArrayBuffer) value = new real.Uint8Array(value);
          if (ArrayBuffer.isView(value)) { if (Array.prototype.join.call(value).indexOf(secret) !== -1) seen.push(where); return; }
          if (depth < 3) Object.keys(value).forEach(function (key) { look(value[key], depth + 1, where); });
        }
        var real = { Uint8Array: Uint8Array };
        function watch(holder, name) {
          var old = holder[name];
          function noted(self, args, result) { if (busy) return; busy = true; try { look(self, 0, name); look(Array.from(args), 0, name); look(result, 0, name); } finally { busy = false; } }
          holder[name] = new Proxy(old, {
            apply: function (f, self, args) { var result = Reflect.apply(f, self, args); noted(self, args, result); return result; },
            construct: function (f, args, target) { var result = Reflect.construct(f, args, target); noted(null, args, result); return result; },
          });
        }
        function spyOnEverything() {
          var typed = Object.getPrototypeOf(Uint8Array), all = [[WeakMap.prototype, 'get'], [WeakMap.prototype, 'set'], [Map.prototype, 'get'], [Map.prototype, 'set'], [typed, 'from'], [typed.prototype, 'slice'], [typed.prototype, 'subarray'],
            [typed.prototype, 'set'], [String, 'fromCharCode'], [String.prototype, 'replace'], [String.prototype, 'charCodeAt'], [JSON, 'stringify'], [JSON, 'parse'], [Object, 'assign'], [Object, 'keys'], [Array.prototype, 'forEach'], [Array.prototype, 'map'],
            [Array.prototype, 'push'], [Array.prototype, 'join'], [Function.prototype, 'apply'], [Promise.prototype, 'then'], [TextDecoder.prototype, 'decode'], [globalThis, 'Uint8Array'], [globalThis, 'btoa'], [globalThis, 'atob']];
          all.forEach(function (pair) { watch(pair[0], pair[1]); });
        }
        """

    @Test func theBytesOfASecretKeyNeverReachAPage() async throws {
        let gcm: String = "{ name: 'AES-GCM', iv: new Uint8Array(12) }"
        let cases: [(code: String, expected: String)] = [
            ("var k = await s.importKey('raw', un(KEY), 'AES-GCM', false, ['encrypt']), text = t('hello'); spyOnEverything(); await s.encrypt(\(gcm), k, text); k.type; k.usages; await err(s.exportKey('raw', k));", ""),
            ("var k = await s.importKey('raw', un(KEY), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']), text = t('hello'); spyOnEverything(); await s.sign('HMAC', k, text);", ""),
            ("var k = await aes('AES-GCM'), w = await aes('AES-GCM', ['wrapKey', 'unwrapKey']), a = await s.wrapKey('raw', k, w, \(gcm)); spyOnEverything(); await s.unwrapKey('raw', a, w, \(gcm), 'AES-GCM', false, ['encrypt']);", ""),
            ("var k = await aes('AES-GCM'), w = await aes('AES-GCM', ['wrapKey', 'unwrapKey']), a = await s.wrapKey('jwk', k, w, \(gcm)); spyOnEverything(); await s.unwrapKey('jwk', a, w, \(gcm), 'AES-GCM', false, ['encrypt']);", ""),
        ]
        for (code, expected) in cases {
            try await check([(Self.spy + code + " busy = true; return Array.from(new Set(seen)).join()", expected)])
        }
    }

    // Web Cryptography Level 2 §14.3.12
    @Test func aWrappedKeyIsReadBack() async throws {
        let gcm: String = "{ name: 'AES-GCM', iv: new Uint8Array(12) }"
        let wrapper: String = "var w = await aes('AES-GCM', ['encrypt', 'wrapKey', 'unwrapKey']);"
        func json(_ text: String) -> String { "s.unwrapKey('jwk', await s.encrypt(\(gcm), w, t('\(text)')), w, \(gcm), 'AES-GCM', true, ['encrypt'])" }
        try await check([
            (wrapper + "var k = await s.unwrapKey('jwk', await s.wrapKey('jwk', await aes('AES-CBC'), w, \(gcm)), w, \(gcm), 'AES-CBC', true, ['decrypt']); return hex(await s.exportKey('raw', k)) + k.usages", "000102030405060708090a0b0c0d0e0fdecrypt"),
            (wrapper + "var p = await s.importKey('jwk', EC, DSA, true, ['sign']), k = await s.unwrapKey('jwk', await s.wrapKey('jwk', p, w, \(gcm)), w, \(gcm), DSA, true, ['sign']); return (await s.exportKey('jwk', k)).d === EC.d", "true"),
            (wrapper + "var p = await s.importKey('jwk', EC, DSA, true, ['sign']), k = await s.unwrapKey('pkcs8', await s.wrapKey('pkcs8', p, w, \(gcm)), w, \(gcm), DSA, false, ['sign']); return [await err(s.exportKey('jwk', k)), await s.verify(SIG, await s.importKey('jwk', PUB, DSA, true, ['verify']), await s.sign(SIG, k, t('x')), t('x'))].join()", "InvalidAccessError,true"),
            (wrapper + "var m = await mac('SHA-256', ['sign']), k = await s.unwrapKey('raw', await s.wrapKey('raw', m, w, \(gcm)), w, \(gcm), { name: 'HMAC', hash: 'SHA-1', length: 22 }, true, ['sign']); return hex(await s.exportKey('raw', k)) + k.algorithm.length", "6b657822"),
            (wrapper + "return err(\(json("not json")))", "DataError"), (wrapper + "return err(\(json("null")))", "DataError"), (wrapper + "return err(\(json("[]")))", "DataError"),
            (wrapper + "return err(\(json(#"{"kty":"oct","k":5}"#)))", "DataError"), (wrapper + "return err(\(json(#"{"kty":"oct","k":"a"}"#)))", "DataError"), (wrapper + "return err(\(json(#"{"kty":"oct"}"#)))", "DataError"),
            (wrapper + "return err(\(json(#"{"kty":"oct","k":"AAECAwQFBgcICQoLDA0ODw","ext":false}"#)))", "DataError"),
            (wrapper + "return err(s.unwrapKey('jwk', new Uint8Array(40), w, \(gcm), 'AES-GCM', true, ['encrypt']))", "OperationError"),
        ])
    }

    @Test func aKeyCannotBeSentAway() async throws {
        try await check([
            ("var k = await mac('SHA-1'); try { structuredClone(k); } catch (e) { return e.name; }", "DataCloneError"),
            ("var k = await mac('SHA-1'); return JSON.stringify(k)", "{}"),
        ])
    }

    private func check(_ cases: [(code: String, expected: String)]) async throws {
        try await ScriptedSite(files: ["/": "<html><body></body></html>"]).open({ (tab: BrowserTab) -> Void in
            for (code, expected) in cases {
                tab.rootFrame.js.engine.setGlobal("__code", .string("(async function () { \(Self.setUp)\n \(code) })()"))
                tab.rootFrame.js.run(script: "test", code: "var result = null; (0, eval)(__code).then(function (value) { result = 'is ' + value; }, function (error) { result = 'threw ' + error; });")
                #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("String(result)") != "null" }), "\(code)")
                #expect(tab.rootFrame.js.evaluate("String(result)") == "is \(expected)", "\(code)")
            }
        })
    }
}
