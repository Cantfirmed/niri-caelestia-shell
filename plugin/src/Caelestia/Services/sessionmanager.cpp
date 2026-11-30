#include "sessionmanager.hpp"

#include <qdbusconnection.h>
#include <qdbuserror.h>
#include <qdbusmessage.h>
#include <qdbuspendingcall.h>
#include <qdbuspendingreply.h>
#include <qdbusreply.h>
#include <qloggingcategory.h>
#include <qprocess.h>

#include "core/toaster.hpp"
#include "util/i18n.hpp"

namespace {

Q_LOGGING_CATEGORY(lcSessionManager, "caelestia.services.sessionmanager", QtInfoMsg)

} // namespace

namespace caelestia::services {

using Qt::StringLiterals::operator""_s;
using util::i18n::mark;

namespace {

const QString k_loginService = u"org.freedesktop.login1"_s;
const QString k_loginPath = u"/org/freedesktop/login1"_s;
const QString k_loginIface = u"org.freedesktop.login1.Manager"_s;
const QString k_sessionIface = u"org.freedesktop.login1.Session"_s;

} // namespace

SessionManager::SessionManager(QObject* parent)
    : QObject(parent) {
    auto bus = getSystemBus();
    if (!bus)
        return;

    bool ok = bus->connect(
        k_loginService, k_loginPath, k_loginIface, u"PrepareForSleep"_s, this, SLOT(handlePrepareForSleep(bool)));
    if (!ok)
        qCWarning(lcSessionManager) << "Failed to connect to PrepareForSleep signal:" << bus->lastError().message();

    auto sessionId = qEnvironmentVariable("XDG_SESSION_ID");
    if (sessionId.isEmpty()) {
        sessionId = u"auto"_s;
    }
    auto sessionMsg = QDBusMessage::createMethodCall(k_loginService, k_loginPath, k_loginIface, u"GetSession"_s);
    sessionMsg.setArguments({ sessionId });
    const QDBusReply<QDBusObjectPath> sessionReply = bus->call(sessionMsg);
    if (!sessionReply.isValid()) {
        qCWarning(lcSessionManager) << "Failed to get session path:" << sessionReply.error().message();
        return;
    }
    m_sessionPath = sessionReply.value().path();

    ok = bus->connect(k_loginService, m_sessionPath, k_sessionIface, u"Lock"_s, this, SLOT(handleLockRequested()));
    if (!ok)
        qCWarning(lcSessionManager) << "Failed to connect to Lock signal:" << bus->lastError().message();

    ok = bus->connect(k_loginService, m_sessionPath, k_sessionIface, u"Unlock"_s, this, SLOT(handleUnlockRequested()));
    if (!ok)
        qCWarning(lcSessionManager) << "Failed to connect to Unlock signal:" << bus->lastError().message();

    auto propMsg = QDBusMessage::createMethodCall(k_loginService, m_sessionPath, u"org.freedesktop.DBus.Properties"_s, u"Get"_s);
    propMsg.setArguments({ k_sessionIface, u"LockedHint"_s });
    const QDBusReply<QDBusVariant> propReply = bus->call(propMsg);
    if (propReply.isValid() && propReply.value().variant().toBool()) {
        qCInfo(lcSessionManager) << "Session is already locked in logind; requesting lock on startup.";
        QMetaObject::invokeMethod(this, &SessionManager::lockRequested, Qt::QueuedConnection);
    }
}

bool SessionManager::exec(const QStringList& command) {
    if (command.isEmpty()) {
        return false;
    }

    static const QHash<QString, void (SessionManager::*)()> k_cmds = {
        { u"logout"_s, &SessionManager::logout },
        { u"suspend"_s, &SessionManager::suspend },
        { u"suspendthenhibernate"_s, &SessionManager::suspendThenHibernate },
        { u"hibernate"_s, &SessionManager::hibernate },
        { u"poweroff"_s, &SessionManager::poweroff },
        { u"reboot"_s, &SessionManager::reboot },
    };

    auto cmd = command.first();
    // Alias systemctl and loginctl to raw dbus calls (only match exact command)
    if ((cmd == u"systemctl"_s || cmd == u"loginctl"_s) && command.size() == 2)
        cmd = command.at(1);
    if (cmd == u"loginctl"_s && command.size() == 3 && command.at(1) == u"terminate-user"_s && command.at(2).isEmpty())
        cmd = u"logout"_s; // Manual alias `loginctl terminate-user ''` -> logout

    // Normalise command
    cmd = cmd.remove(u'-').remove(u'_').toLower();

    const auto methodPtr = k_cmds.value(cmd, nullptr);
    if (methodPtr) {
        (this->*methodPtr)();
        return true;
    }

    return false;
}

void SessionManager::logout() {
    // On Niri, terminating the logind session directly kills sddm-helper and
    // niri-session while niri itself keeps running under user@.service, which
    // crashes SDDM and leaves the user on a dead VT. Ask Niri to quit cleanly
    // so niri-session and sddm-helper exit normally and return to the greeter.
    if (!qEnvironmentVariableIsEmpty("NIRI_SOCKET")) {
        if (QProcess::startDetached(u"niri"_s, { u"msg"_s, u"action"_s, u"quit"_s, u"-s"_s })) {
            return;
        }
        qCWarning(lcSessionManager) << "Failed to launch 'niri msg action quit -s', falling back to logind Terminate";
    }
    callSession(u"Terminate"_s);
}

void SessionManager::suspend() {
    callManager(u"Suspend"_s);
}

void SessionManager::suspendThenHibernate() {
    if (queryHibernateAvailable()) {
        callManager(u"SuspendThenHibernate"_s);
    } else {
        // Fall back to suspend when no hibernate
        qCInfo(lcSessionManager) << "SuspendThenHibernate unavailable, falling back to suspend";
        callManager(u"Suspend"_s);
    }
}

void SessionManager::hibernate() {
    if (queryHibernateAvailable()) {
        callManager(u"Hibernate"_s);
    } else {
        qCWarning(lcSessionManager) << "Hibernate unavailable, ignoring hibernate request";

        Toaster::instance()->toast(mark(u"Hibernate failed"_s), mark(u"Enable hibernation to use this feature."_s),
            u"warning"_s, Toast::Type::Warning);
    }
}

void SessionManager::poweroff() {
    callManager(u"PowerOff"_s);
}

void SessionManager::reboot() {
    callManager(u"Reboot"_s);
}

std::optional<QDBusConnection> SessionManager::getSystemBus() {
    auto bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) {
        qCWarning(lcSessionManager) << "Failed to connect to system bus:" << bus.lastError().message();
        return std::nullopt;
    }
    return bus;
}

bool SessionManager::queryHibernateAvailable() {
    auto bus = getSystemBus();
    if (!bus)
        return false;

    auto hibernateMsg = QDBusMessage::createMethodCall(k_loginService, k_loginPath, k_loginIface, u"CanHibernate"_s);
    const QDBusReply<QString> hibernateReply = bus->call(hibernateMsg);
    if (!hibernateReply.isValid()) {
        qCWarning(lcSessionManager) << "Failed to query hibernate support:" << hibernateReply.error().message();
    } else {
        const auto state = hibernateReply.value();
        return state == u"yes"_s || state == u"challenge"_s;
    }

    return false;
}

void SessionManager::call(const QString& path, const QString& iface, const QString& method, const QVariantList& args) {
    auto bus = getSystemBus();
    if (!bus)
        return;

    auto msg = QDBusMessage::createMethodCall(k_loginService, path, iface, method);
    msg.setArguments(args);

    auto* watcher = new QDBusPendingCallWatcher(bus->asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [method](QDBusPendingCallWatcher* self) {
        const QDBusPendingReply<> reply = *self;
        if (reply.isError())
            qCWarning(lcSessionManager) << "Call to" << method << "failed:" << reply.error().message();
        self->deleteLater();
    });
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks) watcher is parented and self-deletes
}

void SessionManager::callManager(const QString& method) {
    call(k_loginPath, k_loginIface, method, { /* interactive = */ true });
}

void SessionManager::callSession(const QString& method) {
    if (m_sessionPath.isEmpty()) {
        qCWarning(lcSessionManager) << "Cannot call" << method << "- no session path";
        return;
    }

    call(m_sessionPath, k_sessionIface, method);
}

void SessionManager::handlePrepareForSleep(bool sleep) {
    if (sleep) {
        emit aboutToSleep();
    } else {
        emit resumed();
    }
}

void SessionManager::handleLockRequested() {
    emit lockRequested();
}

void SessionManager::handleUnlockRequested() {
    emit unlockRequested();
}

} // namespace caelestia::services
