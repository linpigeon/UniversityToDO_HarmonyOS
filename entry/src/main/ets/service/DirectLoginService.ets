import { http } from '@kit.NetworkKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { DirectLoginCoordinator, LoginResponse, LoginTransport } from './DirectLoginCoordinator';

class NativeLoginTransport implements LoginTransport {
  async post(url: string, body: string, referer: string): Promise<LoginResponse> {
    return this.request(url, http.RequestMethod.POST, body, '', referer);
  }
  async get(url: string, cookie: string, referer: string): Promise<LoginResponse> {
    return this.request(url, http.RequestMethod.GET, '', cookie, referer);
  }
  private async request(url: string, method: http.RequestMethod, body: string, cookie: string,
    referer: string): Promise<LoginResponse> {
    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'Content-Type': 'application/x-www-form-urlencoded;charset=UTF-8',
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
        'Referer': referer, 'Cookie': cookie, 'Accept': '*/*'
      };
      const response = await client.request(url, { method: method, header: headers, extraData: body,
        connectTimeout: 30000, readTimeout: 30000, expectDataType: http.HttpDataType.STRING });
      const result = new LoginResponse(); result.status = response.responseCode;
      result.body = response.result as string; result.cookies = response.cookies ?? '';
      return result;
    } finally { client.destroy(); }
  }
}

async function encryptPigai(password: string): Promise<string> {
  const publicKey = 'MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCYlII16dSwQErDgjIl8BzU4NEL2IzvyWiLNxie3mkpw6eseF/iUVb3bisAFH+lzgnrv/mBOKUMkbqtW2+8en/6r0hj6ctvGT+UOtg4P5LF/jxkbE+cA2fVJK2RaBzeEEbrKOvauVnGkEOvPVl1/NK4NgeN6aSPIK9ECfXcjlEOHwIDAQAB';
  const base64 = new util.Base64Helper();
  const publicBlob: cryptoFramework.DataBlob = { data: base64.decodeSync(publicKey) };
  const generator = cryptoFramework.createAsyKeyGenerator('RSA1024|PRIMES_2');
  const pair = await generator.convertKey(publicBlob, null);
  const cipher = cryptoFramework.createCipher('RSA1024|PKCS1');
  await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, pair.pubKey, null);
  const plaintext: cryptoFramework.DataBlob = { data: new util.TextEncoder().encodeInto(password) };
  const encrypted = await cipher.doFinal(plaintext);
  return base64.encodeToStringSync(encrypted.data);
}

export class DirectLoginService {
  private coordinator: DirectLoginCoordinator = new DirectLoginCoordinator(new NativeLoginTransport(), encryptPigai);
  login(source: string, account: string, password: string): Promise<string> {
    return this.coordinator.login(source, account, password);
  }
}
