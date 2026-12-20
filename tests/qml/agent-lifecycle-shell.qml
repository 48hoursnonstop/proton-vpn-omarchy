import QtQuick
import Quickshell

// Run the production adapter against an echo process in a private runtime.
// Only the replies supplied here can advance an operation.
ShellRoot {
  id: suite
  property var requests: []
  property int phase: 0
  property int ticks: 0
  property string previousRequest: ''
  property int attempts: 0
  property bool finished: false

  AgentState {
    id: agent
    onRequestStarted: function(id, method) { suite.requests.push({id: id, method: method}) }
  }
  ProtonStrings { id: strings; localeName: 'en' }

  function check(ok, message) {
    if (!ok) {
      finished = true
      Qt.callLater(Qt.quit)
      throw new Error('AGENT LIFECYCLE: ' + message)
    }
  }
  function last(method) {
    return requests.filter(function(r) { return r.method === method }).slice(-1)[0]?.id || ''
  }
  function count(method) {
    return requests.filter(function(r) { return r.method === method }).length
  }
  function respond(id, result, error) {
    agent.handleLine(JSON.stringify({ v: 1, type: 'response', id: id,
      ok: !error, result: result || {}, error: error }))
  }
  function snapshot(status, active, known, recent) {
    agent.handleLine(JSON.stringify({ v: 1, type: 'event', event: 'state.snapshot',
      data: { revision: 10, backend: { core_available: true, settings_known: true,
        connection_available: true, connection_availability_known: true },
        account: { status: 'signed_in' },
        connection: { status: status, observation_known: known !== false },
        operations: { active: active || [], recent: recent || [] } } }))
  }
  function handshake() {
    respond(last('hello'), { protocol_version: 1, backend: 'test', request_methods: [
      'account.get', 'connection.observe', 'connection.resolve', 'connection.connect',
      'connection.cancel', 'connection.disconnect', 'profiles.list', 'recents.list',
      'locations.get', 'traffic.get', 'system.launch', 'recents.record' ] })
  }

  Component.onCompleted: {
    agent.ipcBridge.command = ['/usr/bin/cat']
    agent.applyLifecycleCache('{"version":1,"start_with_omarchy":true}')
    agent.quickConnect()
    agent.toggleConnection()
    check(!agent.queuedAgentAction, 'cancel a cold start before the agent is ready')
  }

  Timer {
    interval: 25
    running: !suite.finished
    repeat: true
    onTriggered: {
      if (++suite.ticks > 200) { suite.check(false, 'timeout at phase ' + suite.phase); return }
      switch (suite.phase) {
      case 0:
        if (!suite.last('hello')) return
        suite.handshake()
        suite.snapshot('disconnected')
        suite.check(!suite.count('connection.connect') && !suite.count('connection.resolve'),
          'cold cancellation cannot be replayed')
        suite.check(!suite.count('connection.observe'), 'the valid initial snapshot needs no second observation')
        suite.snapshot('disconnected', [], true, [{id: 'boot-1', kind: 'connection.connect',
          state: 'failed', initiator_client_instance_id: 'agent-autoconnect',
          error: {code: 'connection_timeout', retryable: true}}])
        suite.check(agent.lastErrorCode === 'connection_timeout', 'startup failures have a specific cause')
        suite.snapshot('connected')
        suite.check(!agent.lastError, 'success clears the failed startup message')
        suite.snapshot('disconnected')
        agent.quickConnect()
        suite.previousRequest = suite.last('connection.resolve')
        suite.check(!!suite.previousRequest && agent.connecting, 'resolution shows progress immediately')
        agent.disconnect()
        suite.check(!agent.tunnelOperationBusy && !suite.count('connection.cancel'), 'retire resolution locally')
        agent.quickConnect()
        agent.quickConnect()
        agent.connectProfile({id: 'example'})
        agent.connectCountry({code: 'AU'})
        suite.respond(suite.previousRequest, {connect_params: {}})
        suite.check(suite.count('connection.resolve') === 2 && !suite.count('connection.connect'),
          'a late reply cannot start a tunnel or replace a newer request')
        suite.respond(suite.last('connection.resolve'), {connect_params: {}, post_connect: {id: 'test'}})
        suite.check(suite.count('connection.connect') === 1, 'single connect')
        suite.snapshot('connecting', [{kind: 'connection.connect', state: 'running',
          cancelable: true, stage: 'tunnel.securing_session'}])
        agent.toggleConnection()
        agent.disconnect()
        agent.toggleConnection()
        suite.check(suite.count('connection.cancel') === 1 && !agent.operationCancelable &&
          agent.operationStage === 'tunnel.cancelling', 'one cancellation with immediate feedback')
        suite.respond(suite.last('connection.connect'), null, {code: 'connection_cancelled'})
        suite.respond(suite.last('connection.cancel'), {accepted: true})
        suite.snapshot('disconnected')
        suite.check(!agent.tunnelOperationBusy && !agent.lastError && !agent.queuedPostConnectAction,
          'deliberate cancellation leaves no error or launch')
        agent.quickConnect()
        suite.respond(suite.last('connection.resolve'), {connect_params: {}})
        suite.respond(suite.last('connection.connect'), null, {code: 'connection_timeout', retryable: true})
        suite.check(strings.error(agent.lastErrorCode, '').indexOf('timed out') >= 0,
          'the panel explains the tunnel timeout')
        suite.snapshot('connected')
        agent.disconnect()
        agent.disconnect()
        agent.quickConnect()
        suite.check(suite.count('connection.disconnect') === 1 && agent.operationStage === 'tunnel.disconnecting',
          'one disconnect with immediate progress')
        suite.respond(suite.last('connection.disconnect'), {accepted: true})
        suite.snapshot('disconnected')
        agent.loadLocations(); agent.loadLocations()
        agent.loadProfiles(0); agent.loadProfiles(0)
        agent.loadRecents(0); agent.loadRecents(0)
        suite.check(['locations.get', 'profiles.list', 'recents.list'].every(function(m) {
          return suite.count(m) === 1
        }), 'coalesce concurrent reads')
        agent.storeRevision = 3
        suite.respond(suite.last('profiles.list'), {store_revision: 2, items: []})
        suite.check(suite.count('profiles.list') === 2, 'a newer store revision is still read')
        suite.respond(suite.last('profiles.list'), {store_revision: 2, items: []})
        suite.check(suite.count('profiles.list') === 2, 'a persistently stale reply cannot cause a loop')
        agent.loadProfiles(0)
        suite.respond(suite.last('profiles.list'), {store_revision: 3, items: []})
        agent.loadProfiles(0)
        suite.check(suite.count('profiles.list') === 3, 'reuse the pages for the current store revision')
        suite.snapshot('connected')
        agent.ipcBridge.running = false
        break
      case 1:
        if (!agent.socketRetryTimer.running) return
        suite.check(!agent.connected && !agent.tunnelOperationBusy && !agent.pendingCount,
          'no stale protection or progress after losing the bridge')
        suite.attempts = agent.socketRetryAttempt
        suite.check(suite.attempts === 1, 'first retry')
        break
      case 2:
        if (suite.count('hello') < 2) return
        suite.check(!agent.agentAvailable && agent.socketRetryAttempt === suite.attempts,
          'process creation is not a handshake')
        agent.ipcBridge.running = false
        break
      case 3:
        if (!agent.socketRetryTimer.running) return
        suite.check(agent.socketRetryAttempt === suite.attempts + 1 && agent.socketRetryTimer.interval === 500,
          'backoff increases on a failed handshake')
        break
      case 4:
        if (suite.count('hello') < 3) return
        suite.handshake()
        suite.snapshot('disconnected')
        suite.check(agent.agentAvailable && !agent.socketRetryAttempt, 'only live state resets backoff')
        agent.quickConnect()
        suite.previousRequest = suite.last('connection.resolve')
        suite.check(agent.responseTimer.running && agent.responseTimer.interval === 5000, 'bounded server selection')
        agent.responseTimer.interval = 60
        break
      case 5:
        if (suite.count('hello') < 4) return
        suite.handshake()
        suite.snapshot('disconnected')
        suite.respond(suite.previousRequest, {connect_params: {}})
        suite.check(!agent.tunnelOperationBusy && suite.count('connection.connect') === 2 &&
          agent.lastErrorCode === 'agent_request_timeout', 'a stalled request is abandoned, never replayed')
        agent.quickConnect()
        suite.respond(suite.last('connection.resolve'), {connect_params: {}, post_connect: {id: 'test'}})
        suite.check(agent.responseTimer.interval === 120000, 'allow slow tunnel negotiation')
        agent.responseTimer.interval = 60
        break
      case 6:
        if (suite.count('hello') < 5) return
        suite.handshake()
        suite.snapshot('disconnected')
        suite.check(agent.lastErrorCode === 'agent_request_timeout', 'a failed connect remains visible')
        suite.snapshot('connected', [], false)
        suite.check(agent.lastErrorCode === 'agent_request_timeout', 'wait for a known observation')
        suite.snapshot('connected', [{kind: 'connection.connect', state: 'running'}])
        suite.check(agent.lastErrorCode === 'agent_request_timeout', 'wait for tunnel setup to finish')
        suite.snapshot('connected')
        suite.check(!agent.lastError && !agent.queuedPostConnectAction,
          'clear a missing response warning when a fresh observation confirms the tunnel')
        agent.disconnect()
        suite.check(agent.responseTimer.interval === 20000, 'bound disconnect wait')
        agent.responseTimer.interval = 60
        break
      case 7:
        if (suite.count('hello') < 6) return
        suite.handshake()
        suite.snapshot('connected')
        suite.check(agent.lastErrorCode === 'agent_request_timeout', 'retain a failed disconnect warning')
        suite.snapshot('disconnected')
        suite.check(!agent.lastError, 'clear the warning only once disconnected')
        agent.quickConnect()
        suite.previousRequest = suite.last('connection.resolve')
        agent.shutdown()
        suite.respond(suite.previousRequest, {connect_params: {}})
        break
      case 8:
        if (agent.ipcBridge.running) return
        suite.check(!agent.socketWanted && !agent.socketRetryTimer.running &&
          !agent.reconnectTimer.running && !agent.responseTimer.running && !agent.handshakeTimer.running &&
          !agent.pendingCount && !agent.agentAvailable &&
          suite.count('connection.connect') === 3 && suite.count('connection.disconnect') === 2 &&
          !suite.count('system.launch'), 'shutdown does not wait, launch, reconnect or alter the tunnel')
        suite.finished = true
        console.log('AGENT_LIFECYCLE_QML true')
        Qt.quit()
        return
      }
      ++suite.phase
    }
  }
}
