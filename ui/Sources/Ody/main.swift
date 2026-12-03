import DevKit
import Foundation

AppEngine.migrateDefaults()
let engine = AppEngine.make()
exit(engine.run { ApplicationDelegate.start(engine: engine) })
