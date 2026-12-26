import { AdminOrganizationController } from './admin-organization.controller';

const orgs = [{ id: 'org_a' }, { id: 'org_b' }];
const controller = new AdminOrganizationController({
  listOrganizations: async () => orgs,
  getOrganizationById: async (id: string) => ({ org: { id }, members: [{ userId: 'u1' }] }),
} as any);
const as = (role: string, organizationId?: string) => ({ user: { userId: 'me', email: '', role, organizationId } }) as any;

describe('AdminOrganizationController access', () => {
  it('an organizer reads only their own organization', async () => {
    await expect(controller.getOrganizationById(as('ORGANIZER', 'org_a'), 'org_a')).resolves.toMatchObject({ org: { id: 'org_a' } });
    await expect(controller.getOrganizationById(as('ORGANIZER', 'org_a'), 'org_b')).rejects.toMatchObject({ statusCode: 403 });
    await expect(controller.getOrganizationById(as('ORGANIZER'), 'org_b')).rejects.toMatchObject({ statusCode: 403 });
    await expect(controller.listOrganizations(as('ORGANIZER', 'org_a'))).resolves.toEqual([{ id: 'org_a' }]);
  });

  it('an admin reads all of them', async () => {
    await expect(controller.getOrganizationById(as('ADMIN'), 'org_b')).resolves.toMatchObject({ org: { id: 'org_b' } });
    await expect(controller.listOrganizations(as('ADMIN'))).resolves.toHaveLength(2);
  });
});
