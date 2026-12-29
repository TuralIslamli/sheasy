/** @jest-environment node */
import { fetchPublicMaster } from '../api-server';

jest.mock('server-only', () => ({}));

const fetchMock = jest.fn();
beforeEach(() => {
  fetchMock.mockReset();
  global.fetch = fetchMock;
});

describe('fetchPublicMaster (TECH-18)', () => {
  it.each(['a%b', 'a%25b', '%'])(
    'treats slug %s as not found without calling the API',
    async (slug) => {
      await expect(fetchPublicMaster(slug)).resolves.toEqual({
        status: 'not_found',
      });
      expect(fetchMock).not.toHaveBeenCalled();
    },
  );

  it('treats a firewall 400 with an HTML body as not found', async () => {
    fetchMock.mockResolvedValue(
      new Response('<html>Bad Request</html>', {
        status: 400,
        headers: { 'Content-Type': 'text/html' },
      }),
    );
    await expect(fetchPublicMaster('aynur-nails')).resolves.toEqual({
      status: 'not_found',
    });
  });

  it('keeps a JSON 404 as not found and 429 as rate limited', async () => {
    fetchMock.mockResolvedValueOnce(
      new Response(JSON.stringify({ code: 'MASTER_NOT_FOUND' }), { status: 404 }),
    );
    await expect(fetchPublicMaster('aynur-nails')).resolves.toEqual({
      status: 'not_found',
    });
    fetchMock.mockResolvedValueOnce(new Response('', { status: 429 }));
    await expect(fetchPublicMaster('aynur-nails')).resolves.toEqual({
      status: 'rate_limited',
    });
  });

  it('still reports 5xx as an error', async () => {
    fetchMock.mockResolvedValue(new Response('oops', { status: 502 }));
    await expect(fetchPublicMaster('aynur-nails')).resolves.toEqual({
      status: 'error',
    });
  });
});

// TECH-62: Next keeps a cached copy when the API answers 404.
describe('fetchPublicMaster never serves an old copy (TECH-62)', () => {
  const ok = (displayName: string) =>
    new Response(JSON.stringify({ slug: 'aynur-nails', displayName }));

  it('asks the API without a cache', async () => {
    fetchMock.mockResolvedValue(ok('Aynur'));
    await fetchPublicMaster('aynur-nails');
    const init = fetchMock.mock.calls[0][1];
    expect(init.cache).toBe('no-store');
    expect(init.next).toBeUndefined();
  });

  it('follows the API: changed data, then 404', async () => {
    fetchMock
      .mockResolvedValueOnce(ok('Old'))
      .mockResolvedValueOnce(ok('New'))
      .mockResolvedValueOnce(new Response('{}', { status: 404 }));
    const open = () => fetchPublicMaster('aynur-nails');
    await expect(open()).resolves.toMatchObject({ master: { displayName: 'Old' } });
    await expect(open()).resolves.toMatchObject({ master: { displayName: 'New' } });
    await expect(open()).resolves.toEqual({ status: 'not_found' });
  });
});
