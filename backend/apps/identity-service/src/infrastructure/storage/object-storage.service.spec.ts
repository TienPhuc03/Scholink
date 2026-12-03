import { ObjectStorageService, currentLanIp, presignS3Url } from './object-storage.service';

describe('presignS3Url (SigV4 query-string signing for MinIO)', () => {
  it('matches the published AWS SigV4 presigned GET example', () => {
    // AWS docs "Authenticating Requests: Using Query Parameters" example (virtual-host style, so
    // the bucket host is the origin and "test.txt" is the whole path).
    const url = presignS3Url({
      method: 'GET',
      origin: 'https://examplebucket.s3.amazonaws.com',
      bucket: 'test.txt',
      accessKey: 'AKIAIOSFODNN7EXAMPLE',
      secretKey: 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY',
      expiresInSeconds: 86400,
      now: new Date('2013-05-24T00:00:00Z'),
    });

    expect(url).toContain('X-Amz-Signature=aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404');
  });

  it('keeps the object key path and expiry for an upload URL', () => {
    const url = new URL(
      presignS3Url({
        method: 'PUT',
        origin: 'http://10.0.2.2:9000',
        bucket: 'scholink-documents',
        objectKey: 'uploads/usr_1/cv/ast_1-cv.pdf',
        accessKey: 'k',
        secretKey: 's',
        expiresInSeconds: 900,
      }),
    );

    expect(url.pathname).toBe('/scholink-documents/uploads/usr_1/cv/ast_1-cv.pdf');
    expect(url.searchParams.get('X-Amz-Expires')).toBe('900');
    expect(url.searchParams.get('X-Amz-Signature')).toMatch(/^[0-9a-f]{64}$/);
  });

  it('download links can open inline and keep the file name header ASCII', () => {
    const storage = new ObjectStorageService();
    const disposition = (inline: boolean) =>
      new URL(storage.presignDownload('k/cv.pdf', 300, 'CV "Nguyễn".pdf', inline)).searchParams.get(
        'response-content-disposition',
      );

    expect(disposition(true)).toBe('inline; filename="CV _Nguy_n_.pdf"');
    expect(disposition(false)).toBe('attachment; filename="CV _Nguy_n_.pdf"');
  });
});

describe('currentLanIp (host of presigned links handed to the phone)', () => {
  const nic = (address: string, internal = false) =>
    ({ address, family: 'IPv4', internal, netmask: '', mac: '', cidr: null }) as any;

  it('picks the Wi-Fi address, never WSL/Docker adapters or loopback', () => {
    expect(
      currentLanIp({
        'vEthernet (WSL (Hyper-V firewall))': [nic('172.19.192.1')],
        'Loopback Pseudo-Interface 1': [nic('127.0.0.1', true)],
        'Wi-Fi': [nic('172.20.10.6')],
      }),
    ).toBe('172.20.10.6');
  });

  it('follows a network change and skips link-local addresses', () => {
    expect(currentLanIp({ 'Wi-Fi': [nic('169.254.3.4')], Ethernet: [nic('192.168.1.56')] })).toBe('192.168.1.56');
    expect(currentLanIp({ 'vEthernet (WSL)': [nic('172.19.192.1')] })).toBeUndefined();
  });
});
