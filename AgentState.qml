import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "i18n/Catalogs.js" as Catalogs
import "i18n/Search.js" as Search

// Per-user Rust agent adapter. The Rust agent owns shared state while the
// official Proton Linux core owns every VPN and protection mutation.
QtObject {
  id: root

  readonly property string socketPath: {
    var runtimeDir = Quickshell.env('XDG_RUNTIME_DIR')
    return runtimeDir && runtimeDir.length > 0
      ? runtimeDir + '/proton-omarchy.sock'
      : ''
  }
  readonly property string lifecyclePath: {
    var configHome = Quickshell.env('XDG_CONFIG_HOME')
    if (!configHome || configHome.length === 0)
      configHome = Quickshell.env('HOME') + '/.config'
    return configHome + '/proton-vpn-omarchy/lifecycle.json'
  }

  property bool agentAvailable: false
  property bool lifecyclePreferenceKnown: false
  property bool cachedStartWithOmarchy: true
  property bool frontendDemanded: false
  property bool stopping: false
  property bool resyncNeeded: false
  property bool socketWanted: false
  onSocketWantedChanged: {
    if (socketWanted) handshakeTimer.restart()
    else handshakeTimer.stop()
    if (ipcBridge.running !== socketWanted)
      ipcBridge.running = socketWanted
  }
  property int socketRetryAttempt: 0
  readonly property bool agentConnecting:
    socketPath.length > 0 && socketWanted && !agentAvailable
  property bool coreAvailable: false
  readonly property bool backendReady: coreAvailable // pre-audit compatibility alias
  property bool settingsKnown: false
  property bool connectorInitialized: false
  property bool backendDemanded: false
  property bool backendActivationRequested: false
  property bool connectionObservationRequested: false
  property string queuedAgentAction: ''
  property bool connectionAvailable: false
  property bool connectionAvailabilityKnown: false
  property bool connectionObservationKnown: false
  property string backendCoreVersion: ''
  property bool networkBlockedKnown: false
  property bool networkBlocked: false
  property string accountStatus: 'unknown'
  property string accountName: ''
  property int accountTier: -1
  onAccountTierChanged: {
    if (agentAvailable && signedIn && backendDemanded) Qt.callLater(loadLocations)
  }
  property bool accountCredentialless: false
  property bool twoFactorCodeSupported: false
  property bool twoFactorSecurityKeySupported: false
  property bool ssoSupported: false
  property string backendKind: ''
  property var requestMethods: []
  property var capabilities: []
  readonly property bool reportIssueSupported:
    supportsMethod('report_issue.categories.get') && supportsMethod('report_issue.submit')
  readonly property bool accountUpgradeSupported: supportsMethod('account.upgrade_url')
  readonly property bool accountRefreshSupported: supportsMethod('account.refresh')
  readonly property bool guestHoleActive: operationBusy && operationStage.indexOf('guest_hole.') === 0

  property bool storeReady: false
  property int storeRevision: 0
  property bool onboardingComplete: false
  property string locale: Catalogs.preferredLocale(Qt.locale().name || 'en')
  property bool startWithOmarchy: true
  property bool autoConnect: false
  property bool notificationsEnabled: true
  property bool portForwardingNotificationsEnabled: true
  property bool accountScopeKnown: false
  property int profileCount: 0
  property int recentCount: 0
  property var defaultConnection: ({ type: 'fastest' })
  property bool legacyMigrationAvailable: false
  property var profiles: []
  property int profilesRevision: -1
  property var excludedLocations: []
  property var recents: []
  property int recentsRevision: -1
  property var countries: []
  property var gateways: []
  property var servers: []
  property var installedApps: []
  property int installedAppTotal: 0
  readonly property int installedAppPageSize: 100
  property string desiredAppQuery: ''
  readonly property bool appsLoading: requestPending('apps.get')
  property var reportCategories: []
  property bool reportSubmitted: false
  property var diagnosticsSources: []
  property var diagnosticsFailures: []
  property bool diagnosticsRawContentsExposed: false
  property string diagnosticsSummary: ''
  property bool diagnosticsCopied: false
  readonly property bool reportCategoriesLoading: requestPending('report_issue.categories.get')
  readonly property bool diagnosticsLoading: requestPending('diagnostics.get')
  property int serverTotal: 0
  readonly property int serverPageSize: 100
  property string desiredServerQuery: ''
  property string desiredServerCountry: ''
  property string desiredServerGateway: ''
  property string desiredServerFeature: ''
  property string desiredServerScope: ''
  property string desiredServerLookupQuery: ''
  property var remoteSearchServer: null
  readonly property bool locationsLoading: requestPending('locations.get')
  readonly property bool serversLoading: requestPending('servers.get')
  readonly property bool serverLookupLoading: requestPending('servers.lookup')

  property int revision: 0
  property string status: 'unknown'
  property string activeProfileId: ''
  property string countryCode: ''
  property string entryCountryCode: ''
  property string countryName: ''
  property string hostCountryCode: ''
  property string hostCountryName: ''
  property string city: ''
  property string serverName: ''
  property string serverIp: ''
  property string protocol: ''
  property string connectionErrorCode: ''
  property var networkConflicts: []
  property int restrictionReasonCode: 0
  property int latencyMs: 0
  property bool trafficKnown: false
  property double downloadBytes: 0
  property double uploadBytes: 0
  property double downloadBytesPerSecond: 0
  property double uploadBytesPerSecond: 0
  readonly property QtObject trafficMonitor: ProtonTrafficHistory { vpnState: root }

  function normalizedDefaultConnection(selection) {
    var kind = String(selection && selection.type || '')
    switch (kind) {
    case 'fastest':
    case 'random':
    case 'last':
      return { type: kind }
    case 'profile':
      var profileId = String(selection.profileId || '')
      return profileId !== ''
        ? { type: kind, profileId: profileId }
        : { type: 'fastest' }
    case 'recent':
      var recentId = String(selection.recentId || '')
      return recentId !== ''
        ? { type: kind, recentId: recentId }
        : { type: 'fastest' }
    default:
      return { type: 'fastest' }
    }
  }
  property bool deviceLocationKnown: false
  property string deviceIpAddress: ''
  property string deviceCountryCode: ''
  property string deviceIsp: ''
  property bool networkSecurityKnown: false
  property bool wifiConnected: false
  property bool insecureWifi: false
  property double networkSecurityGeneration: 0

  property string killSwitchMode: 'off'
  property int netShieldLevel: 0
  property bool netShieldStatisticsKnown: false
  property int netShieldMalwareBlocked: 0
  property int netShieldAdsBlocked: 0
  property int netShieldTrackersBlocked: 0
  property bool moderateNat: false
  property bool moderateNatWritable: false
  property bool ipv6: true
  property bool ipv6Writable: false
  property bool ipv6LeakProtection: true
  property bool ipv6LeakProtectionWritable: false
  property bool alternativeRouting: true
  property bool alternativeRoutingWritable: false
  property bool allowLanConnections: false
  property bool allowLanConnectionsWritable: false
  property bool allowLocalDns: false
  property bool allowLocalDnsWritable: false
  property string splitTunnelingMode: 'off'
  property bool splitTunnelingAvailabilityKnown: false
  property bool splitTunnelingAvailable: false
  property bool splitAppPathsSupported: false
  property bool splitIpRangesSupported: false
  property var splitStandardApps: []
  property var splitInverseApps: []
  property var splitStandardIpRanges: []
  property var splitInverseIpRanges: []
  property bool secureCore: false
  property bool portForwarding: false
  property int activePort: 0
  property string selectedProtocol: ''
  property var availableProtocols: []
  property var availableProfileProtocols: []
  property bool protocolWritable: false
  property bool vpnAccelerator: false
  property bool vpnAcceleratorWritable: false
  property bool anonymousCrashReports: false
  property bool anonymousCrashReportsWritable: false
  property bool anonymousUsageStatistics: false
  property bool anonymousUsageStatisticsWritable: false
  property bool connectionFeedbackAvailable: false
  property bool connectionFeedbackViewed: false
  property bool connectionFeedbackSent: false
  property bool connectionFeedbackVisible: false
  property bool connectionFeedbackAutoDismissSupported: false
  property int connectionFeedbackAutoDismissSeconds: 10
  property string connectionFeedbackSessionId: ''
  readonly property ProtonFeedbackTimer connectionFeedbackTimer: ProtonFeedbackTimer {
    exposed: root.connectionFeedbackVisible && root.connected &&
      !root.requestPending('connection.feedback')
    available: root.connectionFeedbackAutoDismissSupported &&
      root.connectionFeedbackAvailable && !root.connectionFeedbackSent
    sessionId: root.connectionFeedbackSessionId
    timeoutSeconds: root.connectionFeedbackAutoDismissSeconds
    onDismissed: root.setConnectionFeedback('dismissed')
  }
  property bool customDns: false
  property var customDnsServers: []
  property bool featuresKnown: false
  property bool featuresWritable: false
  property bool killSwitchWritable: false
  property bool netShieldWritable: false
  property bool customDnsWritable: false
  property bool secureCoreWritable: false
  property bool splitTunnelingWritable: false
  property bool portForwardingWritable: false

  property string lastError: ''
  property string lastErrorCode: ''
  property var lastErrorDetails: null
  property bool lastErrorRetryable: false
  property string lastRequestedAction: ''
  property int nextRequestId: 1
  readonly property string clientInstanceId: 'plugin-' + Date.now() + '-' +
    Math.floor(Math.random() * 0x100000000).toString(16)
  readonly property string clientVersion: '0.9.12'
  property string serverClientInstanceId: ''
  property var pendingRequests: ({})
  property var pendingConnectionRecents: ({})
  property var pendingPostConnectActions: ({})
  property var queuedPostConnectAction: null
  property int pendingCount: 0
  property string lastResponseMethod: ''
  property var activeOperations: []
  property var recentOperations: []
  property string lastHandledOperationId: ''

  readonly property var ownActiveOperation: operationForClient()
  readonly property var foregroundOperation: ownActiveOperation ||
    firstForegroundOperation()
  readonly property string foregroundPendingMethod: firstForegroundPendingMethod()
  readonly property bool operationBusy: foregroundOperation !== null ||
    foregroundPendingMethod.length > 0
  readonly property bool cancelling: requestPending('connection.cancel') ||
    (foregroundOperation !== null && foregroundOperation.stage === 'tunnel.cancelling')
  readonly property bool disconnecting: requestPending('connection.disconnect') ||
    queuedAgentAction === 'disconnect' || status === 'disconnecting' ||
    (foregroundOperation !== null && foregroundOperation.kind === 'connection.disconnect')
  readonly property string operationStage: cancelling ? 'tunnel.cancelling'
    : disconnecting ? 'tunnel.disconnecting'
    : foregroundOperation && foregroundOperation.stage
    ? String(foregroundOperation.stage) : foregroundPendingMethod
    ? localStageForMethod(foregroundPendingMethod) : status === 'connecting' ? 'tunnel.connecting' : ''
  readonly property string operationKind: foregroundOperation && foregroundOperation.kind
    ? String(foregroundOperation.kind) : foregroundPendingMethod
  readonly property bool operationCancelable: !cancelling && !disconnecting &&
    (foregroundOperation ? !!foregroundOperation.cancelable
      : operationKind === 'connection.connect' || operationKind === 'connection.resolve' ||
        status === 'connecting')
  readonly property bool authBusy: operationBusy && (
    (foregroundOperation && foregroundOperation.domain === 'auth_session') ||
    operationKind.indexOf('account.') === 0
  )
  readonly property bool securityKeyPinRequired:
    operationKind === 'account.authenticate_fido2' &&
    (operationStage === 'auth.security_key_pin_required' ||
     operationStage === 'auth.security_key_pin_failed')

  readonly property bool signedIn: accountStatus === 'signed_in'
  readonly property bool connected: agentAvailable && status === 'connected'
  readonly property bool tunnelOperationBusy: queuedAgentAction !== '' ||
    status === 'connecting' || status === 'disconnecting' || methodsBusy([
    'connection.resolve', 'connection.connect', 'connection.cancel',
    'connection.disconnect'
  ])
  readonly property bool configurationOperationBusy: methodsBusy([
    'feature.set', 'protocol.set', 'dns.set', 'split_tunneling.set'
  ])
  readonly property bool tunnelConfigurationBusy: tunnelOperationBusy ||
    configurationOperationBusy
  readonly property bool storeOperationBusy: methodsBusy([
    'onboarding.complete', 'preferences.set', 'profiles.save',
    'profiles.duplicate', 'profiles.delete', 'excluded_locations.set', 'recents.record', 'recents.pin', 'recents.delete',
    'default_connection.set'
  ])
  readonly property bool supportOperationBusy: methodsBusy([
    'report_issue.submit'
  ])
  readonly property bool connecting: cancelling || status === 'connecting' ||
    ((operationKind === 'connection.connect' || operationKind === 'connection.resolve') &&
     operationBusy) || queuedAgentAction === 'quick-connect'
  readonly property bool disconnected: status === 'disconnected'
  readonly property bool killSwitch: killSwitchMode !== 'off'
  readonly property bool netShield: netShieldLevel > 0
  readonly property bool splitTunneling: splitTunnelingMode !== 'off'

  signal stateChangedByUser()
  signal actionRequested(string action)
  signal requestStarted(string requestId, string method)
  signal requestFinished(string requestId, string method, bool ok, string errorCode)
  signal trafficUpdated()

  function applyLifecycleCache(raw) {
    var parsed = null
    try {
      parsed = JSON.parse(String(raw || ''))
    } catch (_error) {
      parsed = null
    }
    cachedStartWithOmarchy = parsed && parsed.version === 1
      ? parsed.start_with_omarchy !== false : true
    lifecyclePreferenceKnown = true
    syncSocketDemand()
  }

  function demandAgent(demanded) {
    frontendDemanded = !!demanded
    syncSocketDemand()
  }

  function socketDemandActive() {
    return !stopping && socketPath.length > 0 && lifecyclePreferenceKnown && (
      cachedStartWithOmarchy || frontendDemanded || resyncNeeded || connected || connecting || operationBusy
    )
  }

  function syncSocketDemand() {
    var shouldConnect = socketDemandActive()
    if (!shouldConnect) {
      socketRetryTimer.stop()
      socketWanted = false
    } else if (!socketRetryTimer.running) {
      socketWanted = true
    }
  }

  function retryAgentNow() {
    if (stopping) return
    socketRetryTimer.stop()
    socketRetryAttempt = 0
    socketWanted = false
    reconnectTimer.restart()
  }

  function markAgentUnavailable() {
    serverClientInstanceId = ''
    agentAvailable = false
    storeRevision = -1
    profilesRevision = -1
    recentsRevision = -1
    status = 'unknown'
    activeOperations = []
    backendActivationRequested = false
    backendKind = ''
    requestMethods = []
    capabilities = []
    coreAvailable = false
    settingsKnown = false
    connectorInitialized = false
    connectionAvailabilityKnown = false
    connectionObservationKnown = false
    connectionObservationRequested = false
  }

  function supportsMethod(method) {
    return requestMethods.indexOf(String(method || '')) >= 0
  }

  function hasCapability(capability) {
    return capabilities.indexOf(String(capability || '')) >= 0
  }

  function scheduleSocketRetry() {
    if (!socketDemandActive() || socketRetryTimer.running)
      return

    socketWanted = false
    socketRetryTimer.interval = Math.min(
      30000,
      250 * Math.pow(2, Math.min(socketRetryAttempt, 7))
    )
    socketRetryAttempt += 1
    socketRetryTimer.restart()
  }

  function operationForClient() {
    var instanceId = serverClientInstanceId || clientInstanceId
    for (var index = 0; index < activeOperations.length; ++index) {
      var operation = activeOperations[index]
      if (operation && operation.initiator_client_instance_id === instanceId &&
          isForegroundMethod(operation.kind))
        return operation
    }
    return null
  }

  function firstForegroundOperation() {
    for (var index = 0; index < activeOperations.length; ++index) {
      var operation = activeOperations[index]
      if (operation && isForegroundMethod(operation.kind)) return operation
    }
    return null
  }

  function firstForegroundPendingMethod() {
    var keys = Object.keys(pendingRequests)
    for (var index = 0; index < keys.length; ++index) {
      var pending = pendingRequests[keys[index]] || {}
      var method = String(pending.method || '')
      if (isForegroundMethod(method)) return method
    }
    if (queuedAgentAction === 'quick-connect') return 'connection.connect'
    if (queuedAgentAction === 'disconnect') return 'connection.disconnect'
    return ''
  }

  // Only user mutations and tunnel transitions occupy the global feedback
  // row. Polling and page-specific reads retain their local loading states so
  // traffic/NetShield refreshes cannot resize the panel once per interval.
  function isForegroundMethod(method) {
    switch (String(method || '')) {
    case 'account.login':
    case 'account.login_guest':
    case 'account.submit_2fa':
    case 'account.authenticate_fido2':
    case 'account.submit_fido2_pin':
    case 'account.cancel_fido2':
    case 'account.logout':
    case 'connection.resolve':
    case 'connection.connect':
    case 'connection.cancel':
    case 'connection.disconnect':
    case 'feature.set':
    case 'protocol.set':
    case 'dns.set':
    case 'split_tunneling.set':
    case 'onboarding.complete':
    case 'preferences.set':
    case 'profiles.save':
    case 'profiles.duplicate':
    case 'profiles.delete':
    case 'excluded_locations.set':
    case 'recents.pin':
    case 'recents.delete':
    case 'default_connection.set':
    case 'report_issue.submit':
      return true
    default:
      return false
    }
  }

  function isSilentBackgroundMethod(method) {
    var value = String(method || '')
    return value === 'traffic.get' || value === 'netshield.stats.get' ||
      value === 'servers.lookup'
  }

  function requestPending(method) {
    return pendingId(method) !== ''
  }

  function pendingId(method) {
    var keys = Object.keys(pendingRequests)
    for (var index = 0; index < keys.length; ++index) {
      if (pendingRequests[keys[index]] &&
          pendingRequests[keys[index]].method === method)
        return keys[index]
    }
    return ''
  }

  function methodsBusy(methods) {
    var allowed = methods || []
    var pendingKeys = Object.keys(pendingRequests)
    for (var pendingIndex = 0; pendingIndex < pendingKeys.length; ++pendingIndex) {
      var pending = pendingRequests[pendingKeys[pendingIndex]] || {}
      if (allowed.indexOf(String(pending.method || '')) >= 0)
        return true
    }
    for (var operationIndex = 0; operationIndex < activeOperations.length;
         ++operationIndex) {
      var operation = activeOperations[operationIndex] || {}
      if (operation.state === 'running' &&
          allowed.indexOf(String(operation.kind || '')) >= 0)
        return true
    }
    return false
  }

  function localStageForMethod(method) {
    switch (String(method || '')) {
    case 'account.login': return 'auth.submitting_credentials'
    case 'account.login_guest': return 'auth.creating_guest_session'
    case 'account.submit_2fa': return 'auth.submitting_two_factor'
    case 'account.authenticate_fido2': return 'auth.scanning_security_keys'
    case 'account.submit_fido2_pin': return 'auth.submitting_security_key_pin'
    case 'account.cancel_fido2': return 'auth.cancelling_security_key'
    case 'account.logout': return 'auth.signing_out'
    case 'connection.connect': return 'tunnel.preparing_connection'
    case 'connection.resolve': return 'tunnel.selecting_server'
    case 'connection.disconnect': return 'tunnel.disconnecting'
    case 'connection.cancel': return 'tunnel.cancelling'
    case 'report_issue.submit': return 'support.submitting_report'
    case 'feature.set': return 'settings.applying_feature'
    case 'protocol.set': return 'settings.applying_protocol'
    case 'dns.set': return 'settings.applying_dns'
    case 'split_tunneling.set': return 'settings.applying_split_tunneling'
    case 'onboarding.complete':
    case 'preferences.set':
    case 'profiles.save':
    case 'profiles.duplicate':
    case 'profiles.delete':
    case 'excluded_locations.set':
    case 'recents.record':
    case 'recents.pin':
    case 'recents.delete':
    case 'default_connection.set': return 'store.saving'
    default: return method ? 'request.submitting' : ''
    }
  }

  function trackRequest(id, method) {
    var next = {}
    var keys = Object.keys(pendingRequests)
    for (var index = 0; index < keys.length; ++index)
      next[keys[index]] = pendingRequests[keys[index]]
    next[id] = {
      method: String(method),
      storeRevision: storeRevision,
      // Seeing "connected" again cannot confirm a switch between servers.
      expectedStatus: method === 'connection.connect' && disconnected ? 'connected'
        : method === 'connection.disconnect' || method === 'connection.cancel' ? 'disconnected' : '',
      started_at_unix_ms: Date.now()
    }
    pendingRequests = next
    pendingCount = Object.keys(next).length
    requestStarted(id, String(method))
    syncSocketDemand()
  }

  function completeRequest(id, ok, errorCode) {
    var key = String(id || '')
    var completed = pendingRequests[key] || null
    var next = {}
    var keys = Object.keys(pendingRequests)
    for (var index = 0; index < keys.length; ++index) {
      if (keys[index] !== key)
        next[keys[index]] = pendingRequests[keys[index]]
    }
    pendingRequests = next
    var remaining = Object.keys(next)
    pendingCount = remaining.length
    var method = completed ? String(completed.method || '') : ''
    lastResponseMethod = method
    requestFinished(key, method, !!ok, String(errorCode || ''))
    syncSocketDemand()
    return method
  }

  function clearPendingRequests(code, message) {
    var keys = Object.keys(pendingRequests)
    for (var index = 0; index < keys.length; ++index) {
      var pending = pendingRequests[keys[index]] || {}
      requestFinished(
        keys[index],
        String(pending.method || ''),
        false,
        String(code || 'agent_disconnected')
      )
    }
    pendingRequests = ({})
    pendingConnectionRecents = ({})
    pendingPostConnectActions = ({})
    queuedPostConnectAction = null
    postConnectTimer.stop()
    pendingCount = 0
    if (code) {
      lastErrorCode = String(code)
      lastError = String(message)
      lastErrorDetails = null
      lastErrorRetryable = true
    }
  }

  function send(method, params) {
    if (stopping) return ''
    if (!ipcBridge.running || (!agentAvailable && method !== 'hello')) {
      lastError = 'Agent socket is not connected'
      lastErrorCode = 'agent_disconnected'
      lastErrorDetails = null
      lastErrorRetryable = true
      return ''
    }

    if (method !== 'hello' && agentAvailable && !supportsMethod(method)) {
      lastError = 'This operation is unavailable on the active Proton backend'
      lastErrorCode = 'feature_unavailable'
      lastErrorDetails = { method: String(method || ''), backend: backendKind }
      lastErrorRetryable = false
      return ''
    }

    var id = String(nextRequestId++)
    var frame = JSON.stringify({
      v: 1,
      id: id,
      type: 'request',
      method: String(method),
      params: params || {}
    }) + '\n'

    if (frame.length > 64 * 1024) {
      lastError = 'Outgoing IPC frame exceeds 64 KiB'
      lastErrorCode = 'frame_too_large'
      lastErrorDetails = null
      lastErrorRetryable = false
      return ''
    }

    trackRequest(id, method)
    ipcBridge.write(frame)
    return id
  }

  function rememberConnectionRecent(requestId, recent) {
    var key = String(requestId || '')
    if (!key || !recent) return
    var next = {}
    var keys = Object.keys(pendingConnectionRecents)
    for (var index = 0; index < keys.length; ++index)
      next[keys[index]] = pendingConnectionRecents[keys[index]]
    next[key] = recent
    pendingConnectionRecents = next
  }

  function takeConnectionRecent(requestId) {
    var key = String(requestId || '')
    var recent = pendingConnectionRecents[key] || null
    var next = {}
    var keys = Object.keys(pendingConnectionRecents)
    for (var index = 0; index < keys.length; ++index) {
      if (keys[index] !== key)
        next[keys[index]] = pendingConnectionRecents[keys[index]]
    }
    pendingConnectionRecents = next
    return recent
  }

  function rememberPostConnectAction(requestId, action) {
    var key = String(requestId || '')
    if (!key || !action) return
    var next = {}
    var keys = Object.keys(pendingPostConnectActions)
    for (var index = 0; index < keys.length; ++index)
      next[keys[index]] = pendingPostConnectActions[keys[index]]
    next[key] = action
    pendingPostConnectActions = next
  }

  function takePostConnectAction(requestId) {
    var key = String(requestId || '')
    var action = pendingPostConnectActions[key] || null
    var next = {}
    var keys = Object.keys(pendingPostConnectActions)
    for (var index = 0; index < keys.length; ++index) {
      if (keys[index] !== key)
        next[keys[index]] = pendingPostConnectActions[keys[index]]
    }
    pendingPostConnectActions = next
    return action
  }

  function schedulePostConnectAction(action) {
    if (!action) return
    if (!supportsMethod('system.launch')) {
      deferFeature('connect_and_go_unavailable',
                   'Connect and Go is unavailable on the current backend.')
      return
    }
    queuedPostConnectAction = action
    postConnectTimer.restart()
  }

  function hello() {
    send('hello', {
      client: 'plugin',
      client_version: clientVersion,
      client_instance_id: clientInstanceId
    })
  }

  function activateBackend() {
    if (stopping) return
    backendDemanded = true
    demandAgent(true)
    if (agentAvailable && !backendActivationRequested) {
      backendActivationRequested = !!send('account.get', {})
    }
  }

  function refreshAccount() {
    return accountRefreshSupported ? send('account.refresh', {}) : ''
  }

  function cancelGuestHole() {
    return send('guest_hole.cancel', {})
  }

  function requestConnectionObservation() {
    if (!agentAvailable || !signedIn || connectionObservationKnown || connectionObservationRequested ||
        requestPending('connection.observe')) return ''
    var id = send('connection.observe', {})
    connectionObservationRequested = !!id
    return id
  }

  function queueAgentAction(action) {
    if (stopping || queuedAgentAction === action) return
    queuedAgentAction = String(action || '')
    if (socketRetryTimer.running) socketRetryTimer.stop()
    activateBackend()
    if (agentAvailable) maybeRunQueuedAction()
  }

  function maybeRunQueuedAction() {
    if (stopping || !queuedAgentAction || !agentAvailable) return
    if (accountStatus === 'signed_out' || accountStatus === 'two_factor_required' ||
        accountStatus === 'error') {
      queuedAgentAction = ''
      requestAction('login')
      return
    }
    if (!signedIn) return
    if (!connectionObservationKnown) {
      requestConnectionObservation()
      return
    }

    var action = queuedAgentAction
    queuedAgentAction = ''
    if (action === 'quick-connect') quickConnect()
    else if (action === 'disconnect') disconnect()
  }

  function login(username, password) {
    return send('account.login', {
      username: String(username || ''),
      password: String(password || '')
    })
  }

  function loginGuest() {
    return send('account.login_guest', {})
  }

  function submitTwoFactor(code) {
    return send('account.submit_2fa', { code: String(code || '') })
  }

  function authenticateWithSecurityKey() {
    return send('account.authenticate_fido2', {})
  }

  function submitSecurityKeyPin(pin) {
    return send('account.submit_fido2_pin', { pin: String(pin || '') })
  }

  function cancelSecurityKey() {
    return send('account.cancel_fido2', {})
  }

  function logout() {
    return send('account.logout', {})
  }

  function openTrustedUrl(rawUrl) {
    var value = String(rawUrl || '').trim()
    if (value.length === 0 || value.length > 2048 || /[\u0000-\u001f]/.test(value)) {
      lastError = 'Refusing an invalid external URL'
      lastErrorCode = 'invalid_external_url'
      return false
    }
    var exact = [
      'https://protonvpn.com',
      'https://www.protonvpn.com',
      'https://proton.me',
      'https://account.proton.me',
      'https://account.protonvpn.com',
      'https://github.com/48hoursnonstop/proton-vpn-omarchy',
      'https://github.com/ProtonVPN',
      'https://www.gnu.org'
    ]
    for (var index = 0; index < exact.length; ++index) {
      if (value === exact[index] || value.indexOf(exact[index] + '/') === 0) {
        Qt.openUrlExternally(value)
        return true
      }
    }
    lastError = 'Refusing an untrusted external URL'
    lastErrorCode = 'untrusted_external_url'
    return false
  }

  function openAccountManagement() {
    return openTrustedUrl('https://account.protonvpn.com/')
  }

  function openCommunityIssue() {
    return openTrustedUrl(
      'https://github.com/48hoursnonstop/proton-vpn-omarchy/issues/new/choose'
    )
  }

  function copyDiagnostics() {
    var text = String(diagnosticsSummary || '').trim()
    if (text.length === 0) return false
    text = 'Frontend: ' + clientVersion + '\n' + text
    Quickshell.execDetached([
      'bash', '-c', 'printf %s ' + Util.shellQuote(text) + ' | wl-copy'
    ])
    diagnosticsCopied = true
    return true
  }

  function openUpgrade() {
    return send('account.upgrade_url', { modal_source: 'OmarchyPlugin' })
  }

  function completeOnboarding(selectedLocale, startAtLogin, connectAtLogin) {
    return send('onboarding.complete', {
      locale: String(selectedLocale || locale || 'en'),
      start_with_omarchy: !!startAtLogin,
      auto_connect: !!connectAtLogin
    })
  }

  function setPreferences(selectedLocale, startAtLogin, connectAtLogin) {
    return send('preferences.set', {
      locale: String(selectedLocale || locale),
      start_with_omarchy: !!startAtLogin,
      auto_connect: !!connectAtLogin,
      notifications_enabled: notificationsEnabled,
      port_forwarding_notifications_enabled: portForwardingNotificationsEnabled
    })
  }

  function setNotifications(enabled) {
    return send('preferences.set', { notifications_enabled: !!enabled })
  }

  function setPortForwardingNotifications(enabled) {
    return send('preferences.set', {
      port_forwarding_notifications_enabled: !!enabled
    })
  }

  function loadProfiles(offset) {
    if (!agentAvailable || requestPending('profiles.list') ||
        (!offset && profilesRevision === storeRevision)) return ''
    return send('profiles.list', { offset: Number(offset || 0), limit: 100 })
  }

  function saveProfile(profile) {
    return send('profiles.save', { profile: profile || {} })
  }

  function duplicateProfile(id, name) {
    return send('profiles.duplicate', {
      id: String(id || ''),
      name: String(name || '')
    })
  }

  function deleteProfile(id) {
    return send('profiles.delete', { id: String(id || '') })
  }

  function loadExcludedLocations() {
    return send('excluded_locations.get', {})
  }

  function setExcludedLocations(items) {
    return send('excluded_locations.set', { items: items || [] })
  }

  function loadRecents(offset) {
    if (!agentAvailable || requestPending('recents.list') ||
        (!offset && recentsRevision === storeRevision)) return ''
    return send('recents.list', { offset: Number(offset || 0), limit: 100 })
  }

  function setRecentPinned(id, pinned) {
    return send('recents.pin', { id: String(id || ''), pinned: !!pinned })
  }

  function deleteRecent(id) {
    return send('recents.delete', { id: String(id || '') })
  }

  function setDefaultConnection(selection) {
    return send('default_connection.set', { selection: selection || {} })
  }

  function resolveConnection(selection) {
    if (tunnelConfigurationBusy || authBusy) return ''
    var params = selection ? { selection: selection } : {}
    return send('connection.resolve', params)
  }

  function loadLocations() {
    if (!agentAvailable || !signedIn || locationsLoading) return ''
    return send('locations.get', {})
  }

  function loadServers(query, countryCode, gatewayName, feature, scope) {
    var nextQuery = Search.normalize(query)
    var nextCountry = String(countryCode || '').trim().toUpperCase()
    var nextGateway = String(gatewayName || '').trim()
    var nextFeature = String(feature || '').trim().toLowerCase()
    var nextScope = String(scope || '').trim().toLowerCase()
    if (nextQuery !== desiredServerQuery || nextCountry !== desiredServerCountry ||
        nextGateway !== desiredServerGateway || nextFeature !== desiredServerFeature ||
        nextScope !== desiredServerScope) {
      servers = []
      serverTotal = 0
      remoteSearchServer = null
      desiredServerLookupQuery = ''
    }
    desiredServerQuery = nextQuery
    desiredServerCountry = nextCountry
    desiredServerGateway = nextGateway
    desiredServerFeature = nextFeature
    desiredServerScope = nextScope
    return send('servers.get', {
      offset: 0,
      limit: serverPageSize,
      query: desiredServerQuery,
      country_code: desiredServerCountry,
      gateway_name: desiredServerGateway,
      feature: desiredServerFeature,
      scope: desiredServerScope
    })
  }

  function lookupServer(query) {
    var canonical = Search.canonicalServerLookup(query)
    if (!canonical || !supportsMethod('servers.lookup')) return ''
    desiredServerLookupQuery = canonical
    remoteSearchServer = null
    return send('servers.lookup', { query: canonical })
  }

  function loadMoreServers() {
    if (serversLoading || servers.length >= serverTotal) return ''
    return send('servers.get', {
      offset: servers.length,
      limit: serverPageSize,
      query: desiredServerQuery,
      country_code: desiredServerCountry,
      gateway_name: desiredServerGateway,
      feature: desiredServerFeature,
      scope: desiredServerScope
    })
  }

  function connectTarget(target, recent) {
    if (tunnelConfigurationBusy || authBusy) return ''
    var requestId = send('connection.connect', { target: target || {} })
    if (requestId && recent)
      rememberConnectionRecent(requestId, recent)
    stateChangedByUser()
    return requestId
  }

  function connectCountry(country, feature) {
    if (!country) return ''
    var requestedFeature = ['secure_core', 'p2p', 'tor'].indexOf(feature) >= 0
      ? feature : 'standard'
    var target = { country_code: String(country.code || '') }
    if (requestedFeature === 'p2p') target.p2p = true
    else if (requestedFeature === 'tor') target.tor = true
    else if (requestedFeature === 'secure_core') target.secure_core = true
    return connectTarget(target, {
      kind: 'country',
      header: String(country.name || country.code || ''),
      description: 'Fastest server',
      countryCode: String(country.code || ''),
      countryName: String(country.name || ''),
      feature: requestedFeature
    })
  }

  function connectLocation(country, location, feature) {
    if (!country || !location) return ''
    var requestedFeature = ['secure_core', 'p2p', 'tor'].indexOf(feature) >= 0
      ? feature : 'standard'
    var state = String(location.state || '')
    var city = String(location.city || '')
    var entryCode = String(location.entryCountryCode || '')
    var entryName = String(location.entryCountryName || entryCode)
    var target = {
      country_code: String(country.code || ''),
      state: state,
      city: city,
      entry_country_code: entryCode
    }
    if (requestedFeature === 'p2p') target.p2p = true
    else if (requestedFeature === 'tor') target.tor = true
    else if (requestedFeature === 'secure_core') target.secure_core = true
    var kind = requestedFeature === 'secure_core' ? 'secureCore'
      : city ? 'city' : state ? 'state' : 'country'
    var locationName = city || state || String(country.name || country.code || '')
    return connectTarget(target, {
      kind: kind,
      header: locationName,
      description: requestedFeature === 'secure_core' && entryName
        ? entryName + ' → ' + String(country.name || country.code || '')
        : 'Fastest server',
      countryCode: String(country.code || ''),
      countryName: String(country.name || ''),
      entryCountryCode: entryCode,
      entryCountryName: entryName,
      state: state,
      city: city,
      feature: requestedFeature
    })
  }

  function connectServer(server) {
    if (!server) return ''
    var gateway = String(server.gateway_name || '')
    var secureCoreServer = !!server.secure_core
    return connectTarget({
      country_code: String(server.country_code || ''),
      server_name: String(server.name || ''),
      gateway_name: gateway,
      secure_core: secureCoreServer
    }, {
      kind: gateway ? 'gatewayServer' : secureCoreServer ? 'secureCore' : 'server',
      header: gateway || String(server.country_name || server.country_code || ''),
      description: String(server.name || ''),
      gatewayName: gateway,
      countryCode: String(server.country_code || ''),
      countryName: String(server.country_name || ''),
      entryCountryCode: String(server.entry_country_code || ''),
      entryCountryName: String(server.entry_country_name || ''),
      city: String(server.city || ''),
      serverName: String(server.name || ''),
      load: Number(server.load || 0)
    })
  }

  function connectGateway(gateway) {
    if (!gateway) return ''
    return connectTarget({ gateway_name: String(gateway.name || '') }, {
      kind: 'gateway',
      header: String(gateway.name || ''),
      description: 'Fastest gateway',
      gatewayName: String(gateway.name || '')
    })
  }

  function connectProfile(profile) {
    if (!profile) return ''
    if (requestPending('connection.resolve')) return ''
    return resolveConnection({
      type: 'profile', profileId: String(profile.id || '')
    })
  }

  function connectRecent(recent) {
    if (!recent || requestPending('connection.resolve')) return ''
    return resolveConnection({
      type: 'recent', recentId: String(recent.id || '')
    })
  }

  function setProtocol(value) {
    if (tunnelConfigurationBusy) return ''
    return send('protocol.set', { value: String(value || '') })
  }

  function setFeature(name, value) {
    if (tunnelConfigurationBusy) return ''
    return send('feature.set', { feature: String(name || ''), value: value })
  }

  function setCustomDns(enabled, servers) {
    if (tunnelConfigurationBusy) return ''
    return send('dns.set', { enabled: !!enabled, servers: servers || [] })
  }

  function refreshTraffic() {
    if (!connected || requestPending('traffic.get')) return ''
    return send('traffic.get', {})
  }

  function refreshNetShieldStatistics() {
    if (!connected || netShieldLevel <= 0 || requestPending('netshield.stats.get')) return ''
    return send('netshield.stats.get', {})
  }

  function setConnectionFeedback(value) {
    if (!connectionFeedbackAvailable || requestPending('connection.feedback')) return ''
    return send('connection.feedback', { value: String(value || '') })
  }

  function loadApps(query) {
    var nextQuery = String(query || '').trim().toLowerCase()
    if (nextQuery !== desiredAppQuery) {
      installedApps = []
      installedAppTotal = 0
    }
    desiredAppQuery = nextQuery
    return send('apps.get', {
      offset: 0, limit: installedAppPageSize, query: desiredAppQuery
    })
  }

  function loadMoreApps() {
    if (appsLoading || installedApps.length >= installedAppTotal) return ''
    return send('apps.get', {
      offset: installedApps.length,
      limit: installedAppPageSize,
      query: desiredAppQuery
    })
  }

  function applySplitTunneling(enabled, mode, standardApps, inverseApps,
                               standardIpRanges, inverseIpRanges) {
    if (tunnelConfigurationBusy) return ''
    return send('split_tunneling.set', {
      enabled: !!enabled,
      mode: String(mode || 'standard'),
      standard: {
        app_paths: standardApps || [],
        ip_ranges: standardIpRanges || []
      },
      inverse: {
        app_paths: inverseApps || [],
        ip_ranges: inverseIpRanges || []
      }
    })
  }

  function loadReportCategories() {
    return send('report_issue.categories.get', {})
  }

  function loadDiagnostics() {
    diagnosticsCopied = false
    return send('diagnostics.get', {})
  }

  function submitReport(category, email, fields, includeLogs) {
    reportSubmitted = false
    return send('report_issue.submit', {
      category: String(category || ''),
      email: String(email || ''),
      fields: fields || {},
      include_logs: includeLogs === true
    })
  }

  function quickConnect() {
    if (stopping || tunnelConfigurationBusy || authBusy || connected) return
    if (!agentAvailable || accountStatus === 'unknown' || accountStatus === 'restoring' ||
        (signedIn && !connectionObservationKnown)) {
      queueAgentAction('quick-connect')
      return
    }
    if (!signedIn) {
      lastError = 'Sign in to Proton VPN first.'
      lastErrorCode = 'not_authenticated'
      requestAction('login')
      return
    }
    if (connectionAvailabilityKnown && !connectionAvailable) {
      lastError = 'Proton Linux connection backend is unavailable.'
      lastErrorCode = 'backend_unavailable'
      return
    }
    resolveConnection(null)
  }

  // No tunnel exists for a queued click or a pending server lookup. Retire
  // that exact request so even a late reply cannot start a new connection.
  function cancelPreparation() {
    if (queuedAgentAction === 'quick-connect') {
      queuedAgentAction = ''
      return true
    }
    var id = pendingId('connection.resolve')
    if (!id) return false
    completeRequest(id, false, 'connection_cancelled')
    return true
  }

  function disconnect() {
    if (stopping || cancelling || disconnecting) return
    if (cancelPreparation() && !connected) return
    if (!agentAvailable || accountStatus === 'unknown' || accountStatus === 'restoring' ||
        (signedIn && !connectionObservationKnown)) {
      queueAgentAction('disconnect')
      return
    }
    if (connecting) cancelConnection()
    else stopTunnel('connection.disconnect')
  }

  function cancelConnection() {
    if (stopping || cancelling || disconnecting || cancelPreparation()) return
    if (connecting && operationCancelable) stopTunnel('connection.cancel')
  }

  function stopTunnel(method) {
    postConnectTimer.stop()
    queuedPostConnectAction = null
    pendingPostConnectActions = ({})
    pendingConnectionRecents = ({})
    if (send(method, {})) stateChangedByUser()
  }

  function toggleConnection() {
    if (stopping || cancelling || disconnecting) return
    if (connecting) cancelConnection()
    else if (tunnelConfigurationBusy || authBusy) return
    else if (connected) disconnect()
    else quickConnect()
  }

  function deferFeature(code, message) {
    lastErrorCode = String(code || 'feature_unavailable')
    lastError = message
    lastErrorDetails = null
    lastErrorRetryable = false
  }

  function toggleKillSwitch() {
    if (tunnelConfigurationBusy) return
    if (!killSwitchWritable) {
      deferFeature('feature_unavailable',
                   'Kill Switch is unavailable on the current Proton backend.')
      return
    }

    send('feature.set', {
      feature: 'kill_switch',
      value: killSwitch ? 'off' : 'standard'
    })
    stateChangedByUser()
  }

  function toggleNetShield() {
    if (tunnelConfigurationBusy) return
    if (!netShieldWritable) {
      deferFeature('feature_unavailable',
                   'NetShield is unavailable on the current Proton backend.')
      return
    }

    send('feature.set', {
      feature: 'netshield',
      value: netShield ? 0 : 2
    })
    stateChangedByUser()
  }

  function toggleSplitTunneling() {
    if (tunnelConfigurationBusy) return
    if (!signedIn) {
      deferFeature('not_authenticated', 'Sign in to Proton VPN first.')
      requestAction('login')
      return
    }
    if (!splitTunnelingWritable ||
        (splitTunnelingAvailabilityKnown &&
         (!splitTunnelingAvailable || !splitAppPathsSupported))) {
      deferFeature('split_tunneling_unavailable',
                   'Split tunneling is unavailable on the current Proton backend.')
      return
    }
    if (!splitTunneling && splitStandardApps.length === 0) {
      deferFeature('split_tunneling_empty_selection',
                   'Configure at least one excluded app first.')
      requestAction('split-tunneling-settings')
      return
    }

    if (splitTunneling) {
      send('split_tunneling.set', {
        enabled: false,
        mode: splitTunnelingMode === 'inverse' ? 'inverse' : 'standard',
        standard: {
          app_paths: splitStandardApps,
          ip_ranges: splitStandardIpRanges
        },
        inverse: {
          app_paths: splitInverseApps,
          ip_ranges: splitInverseIpRanges
        }
      })
    } else {
      send('split_tunneling.set', {
        enabled: true,
        mode: 'standard',
        standard: {
          app_paths: splitStandardApps,
          ip_ranges: splitStandardIpRanges
        },
        inverse: {
          app_paths: splitInverseApps,
          ip_ranges: splitInverseIpRanges
        }
      })
    }
    stateChangedByUser()
  }

  function toggleSecureCore() {
    if (tunnelConfigurationBusy || authBusy) return
    if (!signedIn) {
      deferFeature('not_authenticated', 'Sign in to Proton VPN first.')
      requestAction('login')
      return
    }
    if (!secureCoreWritable ||
        (connectionAvailabilityKnown && !connectionAvailable)) {
      deferFeature('feature_unavailable',
                   'Secure Core is unavailable on the current Proton backend.')
      return
    }

    send('connection.connect', secureCore
      ? {}
      : { target: { secure_core: true } })
    stateChangedByUser()
  }

  function requestAction(action) {
    lastRequestedAction = String(action || '')
    actionRequested(lastRequestedAction)
  }

  function handleLine(line) {
    if (stopping || !line || line.length === 0) return
    if (line.length > 64 * 1024) {
      lastError = 'Incoming IPC frame exceeds 64 KiB'
      return
    }

    var message
    try {
      message = JSON.parse(line)
    } catch (error) {
      lastError = 'Invalid JSON from agent: ' + error
      return
    }

    if (message.v !== 1) {
      lastError = 'Unsupported agent protocol version'
      return
    }

    if (message.type === 'response') {
      if (!Object.prototype.hasOwnProperty.call(pendingRequests, String(message.id))) return
      const requestedRevision = pendingRequests[message.id].storeRevision
      var responseError = message.error || {}
      var completedMethod = completeRequest(
        message.id,
        !!message.ok,
        responseError.code || ''
      )
      var completedRecent = completedMethod === 'connection.connect'
        ? takeConnectionRecent(message.id) : null
      var completedPostConnect = completedMethod === 'connection.connect'
        ? takePostConnectAction(message.id) : null
      if (!message.ok) {
        if (completedMethod === 'account.get') {
          backendActivationRequested = false
          queuedAgentAction = ''
        }
        if (completedMethod === 'connection.observe') {
          connectionObservationRequested = false
          queuedAgentAction = ''
        }
        if (completedMethod === 'connection.connect' &&
            ['connection_cancelled', 'operation_cancelled', 'cancelled'].indexOf(responseError.code) >= 0)
          return
        // High-frequency telemetry has no global feedback surface. Preserve
        // the last user-action result when one of those background polls
        // fails; other read failures remain visible and actionable.
        if (!isSilentBackgroundMethod(completedMethod)) {
          lastError = responseError.message
            ? String(responseError.message)
            : 'Agent request failed'
          lastErrorCode = String(responseError.code || 'request_failed')
          lastErrorDetails = responseError.details || null
          lastErrorRetryable = !!responseError.retryable
        }
        return
      }
      // Passive refreshes must not erase feedback from the last user action.
      // In particular, the one-second traffic poll should never make a
      // connection/authentication error disappear from the panel.
      if (isForegroundMethod(completedMethod)) {
        lastError = ''
        lastErrorCode = ''
        lastErrorDetails = null
        lastErrorRetryable = false
      }
      if (completedMethod === 'hello' && message.result && message.result.protocol_version === 1) {
        backendKind = String(message.result.backend || '')
        requestMethods = Array.isArray(message.result.request_methods)
          ? message.result.request_methods : []
        capabilities = Array.isArray(message.result.capabilities)
          ? message.result.capabilities : []
        serverClientInstanceId = String(
          message.result.client_instance_id || clientInstanceId
        )
      }
      if (message.result && completedMethod === 'store.get')
        applyStoreSnapshot(message.result)
      else if (message.result && completedMethod === 'account.get') {
        if (message.result.logged_in) requestConnectionObservation()
        else maybeRunQueuedAction()
      }
      else if (completedMethod === 'account.refresh') loadLocations()
      else if (completedMethod === 'connection.observe') {
        connectionObservationRequested = false
        // The state event can arrive after this acknowledgement.
        if (connectionObservationKnown) maybeRunQueuedAction()
      }
      else if (message.result && completedMethod === 'profiles.list') {
        if (Number(message.result.store_revision || 0) !== storeRevision) {
          if (requestedRevision !== storeRevision) loadProfiles(0)
          return
        }
        var profilePage = Array.isArray(message.result.items) ? message.result.items : []
        var profileOffset = Number(message.result.offset || 0)
        if (profileOffset === 0) profiles = profilePage
        else if (profileOffset === profiles.length) profiles = profiles.concat(profilePage)
        if (message.result.has_more && profilePage.length > 0)
          loadProfiles(profileOffset + profilePage.length)
        else if (profiles.length === profileCount) profilesRevision = storeRevision
      }
      else if (message.result && completedMethod === 'excluded_locations.get')
        excludedLocations = Array.isArray(message.result.items) ? message.result.items : []
      else if (message.result && completedMethod === 'excluded_locations.set')
        excludedLocations = Array.isArray(message.result.items) ? message.result.items : []
      else if (message.result && completedMethod === 'recents.list') {
        if (Number(message.result.store_revision || 0) !== storeRevision) {
          if (requestedRevision !== storeRevision) loadRecents(0)
          return
        }
        var recentPage = Array.isArray(message.result.items) ? message.result.items : []
        var recentOffset = Number(message.result.offset || 0)
        if (recentOffset === 0) recents = recentPage
        else if (recentOffset === recents.length) recents = recents.concat(recentPage)
        if (message.result.has_more && recentPage.length > 0)
          loadRecents(recentOffset + recentPage.length)
        else if (recents.length === recentCount) recentsRevision = storeRevision
      }
      else if (message.result && completedMethod === 'connection.resolve') {
        if (tunnelConfigurationBusy || authBusy || !signedIn || !agentAvailable) return
        if (!message.result.connect_params) {
          deferFeature('invalid_default_connection', 'Invalid connection target')
          return
        }
        const connectRequest = send('connection.connect', message.result.connect_params)
        if (connectRequest && message.result.recent)
          rememberConnectionRecent(connectRequest, message.result.recent)
        if (connectRequest && message.result.post_connect)
          rememberPostConnectAction(connectRequest, message.result.post_connect)
        if (connectRequest) stateChangedByUser()
      }
      else if (completedMethod === 'connection.connect') {
        if (completedRecent)
          send('recents.record', { recent: completedRecent })
        if (completedPostConnect)
          schedulePostConnectAction(completedPostConnect)
      }
      else if (message.result && completedMethod === 'locations.get') {
        countries = Array.isArray(message.result.countries) ? message.result.countries : []
        gateways = Array.isArray(message.result.gateways) ? message.result.gateways : []
      } else if (message.result && completedMethod === 'servers.get') {
        var responseQuery = String(message.result.query || '')
        var responseCountry = String(message.result.country_code || '')
        var responseGateway = String(message.result.gateway_name || '')
        var responseFeature = String(message.result.feature || '')
        var responseScope = String(message.result.scope || '')
        if (responseQuery === desiredServerQuery && responseCountry === desiredServerCountry &&
            responseGateway === desiredServerGateway &&
            responseFeature === desiredServerFeature && responseScope === desiredServerScope) {
          var responseServers = Array.isArray(message.result.servers)
            ? message.result.servers : []
          var responseOffset = Number(message.result.offset || 0)
          if (responseOffset === 0)
            servers = responseServers
          else if (responseOffset === servers.length)
            servers = servers.concat(responseServers)
          serverTotal = Number(message.result.total || 0)
        }
      } else if (message.result && completedMethod === 'servers.lookup') {
        if (String(message.result.query || '') === desiredServerLookupQuery)
          remoteSearchServer = message.result.server || null
      } else if (message.result && completedMethod === 'traffic.get') {
        trafficKnown = !!message.result.known
        downloadBytes = Number(message.result.download_bytes || 0)
        uploadBytes = Number(message.result.upload_bytes || 0)
        downloadBytesPerSecond = Number(message.result.download_bytes_per_second || 0)
        uploadBytesPerSecond = Number(message.result.upload_bytes_per_second || 0)
        trafficUpdated()
      } else if (message.result && completedMethod === 'feature.set' &&
                 message.result.reconnect_required) {
        lastError = 'Reconnect the VPN to apply this setting.'
        lastErrorCode = 'reconnect_required'
        lastErrorDetails = null
        lastErrorRetryable = false
      } else if (message.result && completedMethod === 'apps.get') {
        if (String(message.result.query || '') === desiredAppQuery) {
          var responseApps = Array.isArray(message.result.apps) ? message.result.apps : []
          var appOffset = Number(message.result.offset || 0)
          if (appOffset === 0) installedApps = responseApps
          else if (appOffset === installedApps.length)
            installedApps = installedApps.concat(responseApps)
          installedAppTotal = Number(message.result.total || 0)
        }
      } else if (message.result && completedMethod === 'report_issue.categories.get') {
        reportCategories = Array.isArray(message.result.categories)
          ? message.result.categories : []
      } else if (message.result && completedMethod === 'report_issue.submit') {
        reportSubmitted = !!message.result.sent
      } else if (message.result && completedMethod === 'diagnostics.get') {
        diagnosticsSources = Array.isArray(message.result.sources)
          ? message.result.sources : []
        diagnosticsFailures = Array.isArray(message.result.failures)
          ? message.result.failures : []
        diagnosticsRawContentsExposed = !!message.result.raw_contents_exposed
        diagnosticsSummary = String(message.result.summary || '')
      } else if (message.result && completedMethod === 'account.upgrade_url') {
        if (message.result.url) openTrustedUrl(String(message.result.url))
      }
      else if (completedMethod === 'profiles.save' ||
               completedMethod === 'profiles.duplicate' ||
               completedMethod === 'profiles.delete')
        loadProfiles(0)
      else if (completedMethod === 'recents.record' || completedMethod === 'recents.pin' ||
               completedMethod === 'recents.delete')
        loadRecents(0)
      if (message.result && message.result.revision !== undefined && message.result.connection)
        applySnapshot(message.result)
      return
    }

    if (message.type === 'event' &&
        (message.event === 'state.snapshot' || message.event === 'state.changed')) {
      if (!serverClientInstanceId || !message.data || !message.data.connection) return
      const first = !agentAvailable
      handshakeTimer.stop()
      socketRetryAttempt = 0
      if (lastErrorCode === 'agent_socket_error' || lastErrorCode === 'agent_disconnected') {
        lastError = ''
        lastErrorCode = ''
        lastErrorDetails = null
        lastErrorRetryable = false
      }
      agentAvailable = true
      applySnapshot(message.data)
      resyncNeeded = false
      if (first && backendDemanded) activateBackend()
    }
  }

  function applySnapshot(snapshot) {
    const previouslyConnected = connected
    revision = Number(snapshot.revision || 0)

    var backend = snapshot.backend || {}
    coreAvailable = !!backend.core_available
    settingsKnown = !!backend.settings_known
    connectorInitialized = !!backend.connector_initialized
    connectionAvailable = !!backend.connection_available
    connectionAvailabilityKnown = !!backend.connection_availability_known
    backendCoreVersion = backend.core_version || ''
    networkBlockedKnown = !!backend.network_blocked_known
    networkBlocked = !!backend.network_blocked
    if (backendActivationRequested && !requestPending('account.get') &&
        (!coreAvailable || backend.error))
      backendActivationRequested = false

    var account = snapshot.account || {}
    accountStatus = String(account.status || 'unknown')
    accountName = account.name || ''
    accountTier = account.tier === null || account.tier === undefined
      ? -1 : Number(account.tier)
    accountCredentialless = !!account.credentialless
    twoFactorCodeSupported = !!account.two_factor_code_supported
    twoFactorSecurityKeySupported = !!account.two_factor_security_key_supported
    ssoSupported = !!account.sso_supported

    applyStoreSnapshot(snapshot.store || {})

    var connection = snapshot.connection || {}
    connectionObservationKnown = !!connection.observation_known
    status = String(connection.status || 'unknown')
    activeProfileId = String(connection.profile_id || '')
    countryCode = connection.country_code || ''
    entryCountryCode = connection.entry_country_code || ''
    countryName = connection.country_name || ''
    hostCountryCode = connection.host_country_code || ''
    hostCountryName = connection.host_country_name || ''
    connectionFeedbackSessionId = connection.connected_at_unix_ms
      ? String(connection.connected_at_unix_ms) : ''
    city = connection.city || ''
    serverName = connection.server_name || ''
    serverIp = connection.server_ip || ''
    protocol = String(connection.protocol || '')
    connectionErrorCode = String(connection.error_code || '')
    networkConflicts = Array.isArray(connection.network_conflicts)
      ? connection.network_conflicts : []
    restrictionReasonCode = Number(connection.restriction_reason_code || 0)
    latencyMs = Number(connection.latency_ms || 0)

    var device = snapshot.device_location || {}
    deviceLocationKnown = !!device.known
    deviceIpAddress = String(device.ip_address || '')
    deviceCountryCode = String(device.country_code || '')
    deviceIsp = String(device.isp || '')

    var networkSecurity = snapshot.network_security || {}
    networkSecurityKnown = !!networkSecurity.known
    wifiConnected = !!networkSecurity.wifi_connected
    insecureWifi = !!networkSecurity.insecure_wifi
    networkSecurityGeneration = Number(networkSecurity.generation || 0)

    var features = snapshot.features || {}
    killSwitchMode = features.kill_switch && features.kill_switch.mode
      ? String(features.kill_switch.mode) : 'off'
    netShieldLevel = features.netshield
      ? Number(features.netshield.level || 0) : 0
    netShieldStatisticsKnown = !!(features.netshield && features.netshield.statistics_known)
    netShieldMalwareBlocked = features.netshield
      ? Number(features.netshield.malware_blocked || 0) : 0
    netShieldAdsBlocked = features.netshield
      ? Number(features.netshield.ads_blocked || 0) : 0
    netShieldTrackersBlocked = features.netshield
      ? Number(features.netshield.trackers_blocked || 0) : 0
    moderateNat = !!(features.moderate_nat && features.moderate_nat.enabled)
    ipv6 = features.ipv6 && features.ipv6.enabled !== undefined
      ? !!features.ipv6.enabled : true
    ipv6LeakProtection = features.ipv6_leak_protection &&
      features.ipv6_leak_protection.enabled !== undefined
      ? !!features.ipv6_leak_protection.enabled : true
    alternativeRouting = features.alternative_routing &&
      features.alternative_routing.enabled !== undefined
      ? !!features.alternative_routing.enabled : true
    allowLanConnections = !!(features.allow_lan_connections &&
      features.allow_lan_connections.enabled)
    allowLocalDns = !!(features.allow_local_dns &&
      features.allow_local_dns.enabled)
    secureCore = !!features.secure_core
    var split = features.split_tunneling || {}
    splitTunnelingMode = split.mode ? String(split.mode) : 'off'
    splitTunnelingAvailabilityKnown = !!split.availability_known
    splitTunnelingAvailable = !!split.available
    splitAppPathsSupported = !!split.app_paths_supported
    splitIpRangesSupported = !!split.ip_ranges_supported
    splitStandardApps = split.standard && split.standard.app_paths
      ? split.standard.app_paths : []
    splitInverseApps = split.inverse && split.inverse.app_paths
      ? split.inverse.app_paths : []
    splitStandardIpRanges = split.standard && split.standard.ip_ranges
      ? split.standard.ip_ranges : []
    splitInverseIpRanges = split.inverse && split.inverse.ip_ranges
      ? split.inverse.ip_ranges : []
    portForwarding = !!(features.port_forwarding && features.port_forwarding.enabled)
    activePort = features.port_forwarding && features.port_forwarding.active_port
      ? Number(features.port_forwarding.active_port) : 0
    selectedProtocol = features.protocol ? String(features.protocol.selected || '') : ''
    availableProtocols = features.protocol && Array.isArray(features.protocol.available)
      ? features.protocol.available : []
    availableProfileProtocols = features.protocol &&
      Array.isArray(features.protocol.profile_available)
      ? features.protocol.profile_available : availableProtocols
    vpnAccelerator = !!(features.vpn_accelerator && features.vpn_accelerator.enabled)
    anonymousCrashReports = !!(features.anonymous_crash_reports &&
      features.anonymous_crash_reports.enabled)
    anonymousUsageStatistics = !!(features.anonymous_usage_statistics &&
      features.anonymous_usage_statistics.enabled)
    var feedbackSeconds = Number(features.connection_feedback &&
      features.connection_feedback.auto_dismiss_seconds)
    connectionFeedbackAutoDismissSupported = feedbackSeconds >= 1 && feedbackSeconds <= 300
    connectionFeedbackAutoDismissSeconds = feedbackSeconds >= 1 && feedbackSeconds <= 300
      ? Math.floor(feedbackSeconds) : 10
    connectionFeedbackAvailable = !!(features.connection_feedback &&
      features.connection_feedback.available)
    connectionFeedbackViewed = !!(features.connection_feedback &&
      features.connection_feedback.viewed)
    connectionFeedbackSent = !!(features.connection_feedback &&
      features.connection_feedback.sent)
    customDns = !!(features.custom_dns && features.custom_dns.enabled)
    customDnsServers = features.custom_dns && Array.isArray(features.custom_dns.servers)
      ? features.custom_dns.servers : []

    var writes = features.writes || {}
    killSwitchWritable = !!writes.kill_switch
    netShieldWritable = !!writes.netshield
    customDnsWritable = !!writes.custom_dns
    secureCoreWritable = !!writes.secure_core
    splitTunnelingWritable = !!writes.split_tunneling
    portForwardingWritable = !!writes.port_forwarding
    protocolWritable = !!writes.protocol
    vpnAcceleratorWritable = !!writes.vpn_accelerator
    anonymousCrashReportsWritable = !!writes.anonymous_crash_reports
    anonymousUsageStatisticsWritable = !!writes.anonymous_usage_statistics
    moderateNatWritable = !!writes.moderate_nat
    ipv6Writable = !!writes.ipv6
    ipv6LeakProtectionWritable = !!writes.ipv6_leak_protection
    alternativeRoutingWritable = !!writes.alternative_routing
    allowLanConnectionsWritable = !!writes.allow_lan_connections
    allowLocalDnsWritable = !!writes.allow_local_dns

    featuresKnown = !!features.known
    featuresWritable = !!features.writable

    var operations = snapshot.operations || {}
    activeOperations = Array.isArray(operations.active)
      ? operations.active : []
    recentOperations = Array.isArray(operations.recent)
      ? operations.recent : []

    if (recentOperations.length > 0) {
      const latest = recentOperations[0] || {}
      const instanceId = serverClientInstanceId || clientInstanceId
      const failedStartup = latest.kind === 'connection.connect' && latest.state === 'failed' &&
        latest.initiator_client_instance_id === 'agent-autoconnect' && signedIn &&
        !tunnelOperationBusy && (disconnected || status === 'error')
      if (latest.id && latest.id !== lastHandledOperationId &&
          (latest.initiator_client_instance_id === instanceId || failedStartup)) {
        lastHandledOperationId = String(latest.id)
        if (latest.state === 'failed') {
          var operationError = latest.error || {}
          lastErrorCode = String(operationError.code || 'operation_failed')
          lastError = 'Proton VPN operation failed'
          lastErrorDetails = operationError.details || null
          lastErrorRetryable = !!operationError.retryable
        }
      }
    }

    var backendError = backend.error || ''
    var connectionError = connection.error || ''
    const requestConfirmed = lastErrorCode === 'agent_request_timeout' && lastErrorDetails &&
      lastErrorDetails.expectedStatus === status && connectionObservationKnown && !tunnelOperationBusy
    const connectionRestored = connected && !previouslyConnected &&
      ['connection_timeout', 'networkmanager_error', 'connection_failed'].indexOf(lastErrorCode) >= 0
    if (connectionError) {
      lastErrorCode = connectionErrorCode || 'connection_failed'
      lastError = String(connectionError)
      lastErrorRetryable = connectionErrorCode !== 'p2p_not_allowed'
    } else if (backendError) {
      lastErrorCode = 'backend_unavailable'
      lastError = String(backendError)
      lastErrorRetryable = true
    } else if (lastErrorCode === 'stale_connection' || requestConfirmed || connectionRestored) {
      lastErrorCode = ''
      lastError = ''
      lastErrorDetails = null
      lastErrorRetryable = false
    }
    if (signedIn && !connectionObservationKnown && backendDemanded)
      requestConnectionObservation()
    maybeRunQueuedAction()
  }

  function applyStoreSnapshot(store) {
    if (!store || store.revision === undefined) return
    var previousRevision = storeRevision
    storeReady = !!store.ready
    storeRevision = Number(store.revision || 0)
    onboardingComplete = !!store.onboarding_complete
    locale = onboardingComplete
      ? Catalogs.preferredLocale(store.locale || 'en')
      : Catalogs.preferredLocale(Qt.locale().name || 'en')
    startWithOmarchy = store.start_with_omarchy === undefined
      ? true : !!store.start_with_omarchy
    autoConnect = !!store.auto_connect
    notificationsEnabled = store.notifications_enabled === undefined
      ? true : !!store.notifications_enabled
    portForwardingNotificationsEnabled =
      store.port_forwarding_notifications_enabled === undefined
        ? true : !!store.port_forwarding_notifications_enabled
    accountScopeKnown = !!store.account_scope_known
    profileCount = Number(store.profile_count || 0)
    recentCount = Number(store.recent_count || 0)
    defaultConnection = normalizedDefaultConnection(store.default_connection)
    legacyMigrationAvailable = !!store.migration_available

    if (storeRevision !== previousRevision && agentAvailable) {
      if (profileCount > 0 || profiles.length > 0) loadProfiles(0)
      if (recentCount > 0 || recents.length > 0) loadRecents(0)
    }
    syncSocketDemand()
  }

  property FileView lifecycleFile: FileView {
    path: root.lifecyclePath
    watchChanges: true
    printErrors: false
    onLoaded: root.applyLifecycleCache(text())
    onLoadFailed: root.applyLifecycleCache('')
    onFileChanged: reload()
  }

  property Timer socketRetryTimer: Timer {
    repeat: false
    onTriggered: root.socketWanted = root.socketDemandActive()
  }

  property Timer reconnectTimer: Timer {
    interval: 100
    repeat: false
    onTriggered: root.socketWanted = root.socketDemandActive()
  }

  property Timer postConnectTimer: Timer {
    interval: 1000
    repeat: false
    onTriggered: {
      var action = root.queuedPostConnectAction
      root.queuedPostConnectAction = null
      if (action && root.connected && !root.tunnelOperationBusy)
        root.send('system.launch', action)
    }
  }

  // Do not wait on NetworkManager, or release the kill switch, when the bar
  // disappears. The service owns the tunnel even when the shell reloads.
  function shutdown() {
    if (stopping) return
    stopping = true
    socketRetryTimer.stop()
    reconnectTimer.stop()
    handshakeTimer.stop()
    responseTimer.stop()
    postConnectTimer.stop()
    queuedAgentAction = ''
    queuedPostConnectAction = null
    if (pendingCount) clearPendingRequests('', '')
    markAgentUnavailable()
    ipcBridge.stdinEnabled = false
    socketWanted = false
  }

  property Connections applicationSignals: Connections {
    target: Qt.application
    function onAboutToQuit() { root.shutdown() }
  }
  Component.onDestruction: shutdown()

  property Timer handshakeTimer: Timer {
    interval: 5000
    onTriggered: {
      if (root.agentAvailable || root.stopping) return
      if (ipcBridge.running) ipcBridge.running = false
      else root.scheduleSocketRetry()
    }
  }

  // A stalled bridge can stay alive with a request in flight. Reopen only
  // the local channel. The next snapshot tells us what the service did.
  property Timer responseTimer: Timer {
    readonly property string watched: root.queuedAgentAction ||
      root.pendingId('connection.cancel') || root.pendingId('connection.disconnect') ||
      root.pendingId('connection.resolve') || root.pendingId('connection.connect') ||
      root.pendingId('connection.observe') || root.pendingId('traffic.get')
    onWatchedChanged: {
      if (!watched || root.stopping) {
        stop()
        return
      }
      var method = (root.pendingRequests[watched] || {}).method
      interval = method === 'connection.resolve' ? 5000
        : method === 'connection.connect' ? 120000
        : method === 'connection.disconnect' || method === 'connection.cancel' ? 20000
        : 15000
      restart()
    }
    onTriggered: {
      if (!watched || root.stopping) return
      const request = root.pendingRequests[watched] || {}
      root.queuedAgentAction = ''
      root.resyncNeeded = true
      root.markAgentUnavailable()
      if (request.method === 'traffic.get') root.clearPendingRequests('', '')
      else {
        root.clearPendingRequests('agent_request_timeout', 'The Proton VPN agent did not respond in time.')
        if (request.expectedStatus) root.lastErrorDetails = {expectedStatus: request.expectedStatus}
      }
      if (ipcBridge.running) ipcBridge.running = false
      else root.scheduleSocketRetry()
    }
  }

  // Quickshell 0.3 SplitParser has no pre-delimiter size limit. The bundled
  // Rust bridge validates each direction before stdout reaches SplitParser,
  // so a local peer cannot make the shell accumulate an unbounded line.
  property Process ipcBridge: Process {
    id: ipcBridge
    command: ['/usr/bin/proton-omarchy-agent', '--ipc-bridge']
    running: false
    stdinEnabled: true

    stdout: SplitParser {
      splitMarker: '\n'
      onRead: data => root.handleLine(data)
    }

    onStarted: {
      if (root.stopping || !root.socketWanted) {
        running = false
        return
      }
      root.socketRetryTimer.stop()
      root.hello()
    }

    onExited: function(exitCode) {
      if (root.stopping) return
      root.handshakeTimer.stop()
      if (root.socketWanted && (root.connected || root.tunnelOperationBusy))
        root.resyncNeeded = true
      root.clearPendingRequests('', '')
      root.markAgentUnavailable()
      if (root.socketWanted && root.socketDemandActive()) {
        if (root.lastErrorCode !== 'agent_request_timeout') {
          root.lastError = 'Unable to reach the Proton VPN agent'
          root.lastErrorCode = 'agent_socket_error'
          root.lastErrorDetails = { bridge_exit: Number(exitCode) }
          root.lastErrorRetryable = true
        }
        root.scheduleSocketRetry()
      } else root.socketWanted = false
    }
  }
}
