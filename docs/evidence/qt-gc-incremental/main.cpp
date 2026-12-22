// c++ -std=c++20 -fPIC main.cpp -o repro $(pkg-config --cflags --libs Qt6Qml) \
//   -I/usr/include/qt6/QtQml/6.12.1{,/QtQml} -I/usr/include/qt6/QtCore/6.12.1{,/QtCore}
#include <QtCore/QCoreApplication>
#include <QtQml/QQmlComponent>
#include <QtQml/QQmlEngine>
#include <QtQml/QQmlProperty>
#include <private/qv4engine_p.h>
#include <private/qv4mm_p.h>
#include <private/qv4qobjectwrapper_p.h>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QQmlEngine engine;
    QV4::ExecutionEngine *v4 = engine.handle();
    QQmlComponent component(&engine);
    component.setData("import QtQml\nQtObject { property int value: 42 }", QUrl::fromLocalFile("/Leaf.qml"));
    QObject *leaf = component.create();
    QJSEngine::setObjectOwnership(leaf, QJSEngine::JavaScriptOwnership);
    QV4::QObjectWrapper::ensureWrapper(v4, leaf);
    QObject owner; // C++-owned, like a QQuickItem's visual or window parent
    QJSEngine::setObjectOwnership(&owner, QJSEngine::CppOwnership);

    // One collection, cut where the 5 ms budget may cut it: after the weak
    // values were visited and before the unmarked wrappers are destroyed.
    QV4::GCStateMachine *gc = v4->memoryManager->gcStateMachine.get();
    gc->reset();
    v4->memoryManager->gcBlocked = QV4::MemoryManager::NormalBlocked;
    const auto step = [gc] { gc->state = gc->stateInfoMap[int(gc->state)].execute(gc, gc->stateData); };
    while (gc->state <= QV4::GCState::MarkWeakValues)
        step();
    leaf->setParent(&owner);
    while (gc->state != QV4::GCState::Invalid)
        step();
    v4->memoryManager->gcBlocked = QV4::MemoryManager::Unblocked;

    QCoreApplication::processEvents();
    const QVariant value = QQmlProperty::read(leaf, "value");
    qInfo() << "parent alive:" << (leaf->parent() == &owner) << "value:" << value;
    return value.toInt() == 42 ? 0 : 1;
}
