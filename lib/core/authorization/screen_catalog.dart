import 'access_subject.dart';
import 'evaluate_access.dart';

class ScreenCapability {
  final String id;
  final String kind;
  final CapabilityGate gate;

  const ScreenCapability({
    required this.id,
    required this.kind,
    required this.gate,
  });
}

class ScreenDefinition {
  final String id;
  final List<String> surfaces;
  final CapabilityGate viewAny;
  final List<ScreenCapability> capabilities;

  const ScreenDefinition({
    required this.id,
    required this.surfaces,
    required this.viewAny,
    this.capabilities = const [],
  });
}

CapabilityGate _p(List<String> permissions) =>
    CapabilityGate(permissions: permissions);

ScreenCapability _cap(String id, String permission, {String kind = 'button'}) =>
    ScreenCapability(id: id, kind: kind, gate: _p([permission]));

ScreenDefinition _view(
  String id, {
  required List<String> surfaces,
  List<String> permissions = const [],
  List<ScreenCapability> capabilities = const [],
}) {
  return ScreenDefinition(
    id: id,
    surfaces: surfaces,
    viewAny: CapabilityGate(permissions: permissions),
    capabilities: capabilities,
  );
}

/// App-only screen gated by a single server capability.
ScreenDefinition _capabilityScreen(String id, String capability) {
  return ScreenDefinition(
    id: id,
    surfaces: _appOnly,
    viewAny: CapabilityGate(
      permissions: const [],
      roles: const [],
      capability: capability,
    ),
  );
}

const List<String> _adminApp = ['admin', 'app'];

/// `capabilityAccess("club_members.annual_continuations", ["club_members:approve"])`.
const CapabilityGate _annualContinuationsGate = CapabilityGate(
  permissions: ['club_members:approve'],
  capability: 'club_members.annual_continuations',
);
const List<String> _appOnly = ['app'];

/// App-surface screens. Dual-surface entries copy the TS family file.
final List<ScreenDefinition> kAppScreenCatalog = [
  _view(
    'activities',
    surfaces: _adminApp,
    permissions: ['activities:read'],
    capabilities: [
      _cap('create', 'activities:create'),
      _cap('update', 'activities:update'),
    ],
  ),
  // Union/division roles hold club_members:approve but the API answers 403:
  // the server capability gates it, the permission stays as a second check.
  const ScreenDefinition(
    id: 'annual_continuations',
    surfaces: _adminApp,
    viewAny: _annualContinuationsGate,
    capabilities: [
      ScreenCapability(
        id: 'enroll',
        kind: 'button',
        gate: _annualContinuationsGate,
      ),
    ],
  ),
  _view(
    'annual-folders-rankings',
    surfaces: _adminApp,
    permissions: ['rankings:read'],
  ),
  _view('app-classes', surfaces: _appOnly, permissions: ['classes:read']),
  _view('app-club', surfaces: _appOnly, permissions: ['clubs:update']),
  _view(
    'app-grouped-class',
    surfaces: _appOnly,
    permissions: ['classes:submit_progress'],
  ),
  // Autorizadores de investidura (director-lf, assistant-lf, pastor): el
  // servidor lo publica como `investiture.authorize_requests`.
  const ScreenDefinition(
    id: 'app-investiture-authorizer',
    surfaces: _appOnly,
    viewAny: CapabilityGate(
      permissions: [],
      roles: [],
      capability: 'investiture.authorize_requests',
    ),
  ),
  _view(
    'app-materials',
    surfaces: _appOnly,
    permissions: ['materiales:create', 'materiales:upload-receipt'],
  ),
  _view(
    'app-materials-new',
    surfaces: _appOnly,
    permissions: ['materiales:create'],
  ),
  // `club_roles:read` es lo que pide la lista de miembros: abre la consulta al
  // instructor, que no tiene `users:read_detail` y recibe la ficha básica.
  _view(
    'app-members',
    surfaces: _appOnly,
    permissions: ['users:read_detail', 'club_roles:read'],
  ),
  // Directiva de la sección: presenta, agrega, quita y cambia la fecha de
  // investidura (backend `MARK_ROLES` → `investiture.board`).
  const ScreenDefinition(
    id: 'app-section-investiture',
    surfaces: _appOnly,
    viewAny: CapabilityGate(
      permissions: [],
      roles: [],
      capability: 'investiture.board',
    ),
  ),
  // Leer unidades basta para abrir la pantalla: los líderes de unidad solo
  // tienen `units:read`. Quién ve el acceso en Inicio y qué unidades lista lo
  // decide `canSeeSectionUnits` o el liderazgo de una unidad.
  _view('app-units', surfaces: _appOnly, permissions: ['units:read']),
  _view(
    'campamentos-list-local',
    surfaces: _adminApp,
    permissions: ['camporees:read'],
    capabilities: [
      _cap('create', 'camporees:create'),
      _cap('delete', 'camporees:delete'),
      _cap('events.create', 'camporee_events:create'),
      _cap('events.delete', 'camporee_events:delete'),
      _cap('events.update', 'camporee_events:update'),
      _cap(
        'orders.configure_offering',
        'camporee-orders:offering-configure',
        kind: 'section',
      ),
      _cap('scoring.read', 'camporee_events:read', kind: 'section'),
      _cap('supplies.configure', 'camporee-supplies:configure'),
      _cap('supplies.deliver', 'camporee-supplies:deliver'),
      _cap('supplies.review_pay', 'camporee-supplies:review-pay'),
      _cap('update', 'camporees:update'),
      _cap('venues.create', 'camporee_events:create'),
      _cap('venues.delete', 'camporee_events:delete'),
      _cap('venues.update', 'camporee_events:update'),
    ],
  ),
  _view(
    'club-inventory',
    surfaces: _adminApp,
    permissions: ['inventory:read'],
    capabilities: [
      _cap('create', 'inventory:create'),
      _cap('delete', 'inventory:delete'),
      _cap('update', 'inventory:update'),
    ],
  ),
  _view(
    'clubs-evidence-folders-list',
    surfaces: _adminApp,
    permissions: ['evidence_folders:read'],
  ),
  // Panel de coordinación: roles globales de administración, coordinación y
  // Campo (`coordination.hub_view`, calculado por el servidor).
  const ScreenDefinition(
    id: 'coordinator-hub',
    surfaces: _appOnly,
    viewAny: CapabilityGate(
      permissions: [],
      roles: [],
      capability: 'coordination.hub_view',
    ),
  ),
  _view(
    'finances',
    surfaces: _adminApp,
    permissions: ['finances:read'],
    capabilities: [
      _cap('create', 'finances:create'),
      _cap('delete', 'finances:delete'),
      _cap('update', 'finances:update'),
    ],
  ),
  _view(
    'insurance-by-section',
    surfaces: _adminApp,
    permissions: ['insurance:read'],
  ),
  _view(
    'reports-list',
    surfaces: _adminApp,
    permissions: ['reports:read'],
  ),
  _view(
    'resources-list',
    surfaces: _adminApp,
    permissions: ['resources:read'],
    capabilities: [
      _cap('create', 'resources:create'),
      _cap('delete', 'resources:delete'),
      _cap('update', 'resources:update'),
    ],
  ),
  // Territorial supervision (Union / Division), one screen per function. Each
  // is gated by the capability the server computes for it.
  _capabilityScreen(
    'supervision-annual-progress',
    'annual_progress.view_territory',
  ),
  _capabilityScreen('supervision-clubs', 'clubs.view_territory'),
  _capabilityScreen('supervision-enrollments', 'club_enrollments.validate'),
  _capabilityScreen('supervision-folders', 'folders.view'),
  _capabilityScreen('supervision-hub', 'supervision.app_view'),
  _capabilityScreen(
    'supervision-operations',
    'analytics.operations_dashboard',
  ),
  _capabilityScreen('supervision-reports', 'reports.view_territory'),
  _capabilityScreen('supervision-requests', 'requests.review_territory'),
  _capabilityScreen(
    'supervision-union-camporee-approvals',
    'union_camporees.approve_registrations',
  ),
  _capabilityScreen(
    'supervision-union-camporee-orders',
    'camporee_orders.configure_offering',
  ),
  _capabilityScreen(
    'supervision-union-camporees',
    'union_camporees.approve_registrations',
  ),
];

final Map<String, ScreenDefinition> _byId = {
  for (final screen in kAppScreenCatalog) screen.id: screen,
};

ScreenDefinition? getScreen(String screenId) => _byId[screenId];

bool canViewScreen(AccessSubject subject, String screenId) {
  final screen = getScreen(screenId);
  if (screen == null) return false;
  return evaluateAccess(subject, screen.viewAny);
}

bool canCapability(
  AccessSubject subject,
  String screenId,
  String capabilityId,
) {
  final screen = getScreen(screenId);
  if (screen == null) return false;
  for (final capability in screen.capabilities) {
    if (capability.id == capabilityId) {
      return evaluateAccess(subject, capability.gate);
    }
  }
  return false;
}
