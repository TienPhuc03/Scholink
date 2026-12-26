import * as http from 'http';
import { AddressInfo } from 'net';
import { PassThrough } from 'stream';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import { RateLimitGuard } from '@shared';
import { ReverseProxyMiddleware } from './proxy.middleware';

describe('ReverseProxyMiddleware body forwarding', () => {
  let server: http.Server;
  let received: { body: string; contentLength?: string }[];

  beforeAll(async () => {
    server = http.createServer((req, res) => {
      let body = '';
      req.on('data', (c) => (body += c));
      req.on('end', () => {
        received.push({ body, contentLength: req.headers['content-length'] });
        res.writeHead(200, { 'content-type': 'application/json' });
        res.end('{"ok":true}');
      });
    });
    await new Promise<void>((resolve) => server.listen(0, resolve));
    process.env.COLLABORATION_SERVICE_URL = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  });

  afterAll(async () => {
    delete process.env.COLLABORATION_SERVICE_URL;
    await new Promise((resolve) => server.close(resolve));
  });

  beforeEach(() => (received = []));

  // Mimics a request whose stream express.json() has already drained into req.body.
  async function proxy(rawBody: string, parsedBody: unknown) {
    const req: any = new PassThrough();
    req.end(rawBody);
    req.resume();
    await new Promise((resolve) => req.on('end', resolve));
    Object.assign(req, {
      method: 'POST',
      originalUrl: '/api/v1/teams/team_1/join-requests',
      headers: { 'content-type': 'application/json', 'content-length': String(rawBody.length) },
      body: parsedBody,
    });

    const res: any = new PassThrough();
    res.headersSent = false;
    res.writeHead = jest.fn();
    res.status = jest.fn(() => res);
    res.json = jest.fn();
    const done = new Promise((resolve) => res.on('finish', resolve));

    await new ReverseProxyMiddleware().use(req, res, jest.fn());
    await done;
    return res;
  }

  it('re-sends an empty JSON body instead of hanging until timeout', async () => {
    const res = await proxy('{}', {});
    expect(res.writeHead).toHaveBeenCalledWith(200, expect.anything());
    expect(received).toEqual([{ body: '{}', contentLength: '2' }]);
  });

  it('forwards a non-empty JSON body unchanged', async () => {
    await proxy('{"message":"hi"}', { message: 'hi' });
    expect(received).toEqual([{ body: '{"message":"hi"}', contentLength: '16' }]);
  });
});

describe('ReverseProxyMiddleware rate limit', () => {
  const jwt = new JwtService({ secret: 'rate-limit-test-secret-0123456789' });

  /** Status after [count] requests from one IP; undefined = passed the limit check. */
  async function lastStatus(middleware: ReverseProxyMiddleware, authorization: string, count: number) {
    let status: number | undefined;
    for (let i = 0; i < count; i++) {
      status = undefined;
      const req: any = { method: 'GET', originalUrl: '/api/v1/teams/me', path: '/', ip: '203.0.113.7', headers: { authorization }, readableEnded: true };
      const res: any = { setHeader: jest.fn(), status: (s: number) => ((status = s), res), json: jest.fn() };
      // Port 9 is closed: a request that passes the limit ends as 503.
      process.env.COLLABORATION_SERVICE_URL = 'http://127.0.0.1:9';
      await new Promise<void>((resolve) => {
        res.json = () => resolve();
        void middleware.use(req, res, jest.fn());
      });
    }
    delete process.env.COLLABORATION_SERVICE_URL;
    return status;
  }

  it('counts students behind one IP separately, but forged tokens together', async () => {
    const middleware = new ReverseProxyMiddleware(new RateLimitGuard(new Reflector()), jwt);
    const token = (sub: string) => `Bearer ${jwt.sign({ sub, typ: 'access' })}`;
    expect(await lastStatus(middleware, token('a'), 121)).toBe(429);
    expect(await lastStatus(middleware, token('b'), 1)).toBe(503);

    const forger = new JwtService({ secret: 'someone-elses-secret-0123456789abc' });
    let status: number | undefined;
    for (let i = 0; i < 121; i++) {
      status = await lastStatus(middleware, `Bearer ${forger.sign({ sub: `x${i}`, typ: 'access' })}`, 1);
    }
    expect(status).toBe(429);
  });
});
