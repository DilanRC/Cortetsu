pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "SurfaceRegistry.js" as SurfaceRegistry

// The visual variants from outside (SurfaceRegistry.js, components): which
// one draws each component, and a choice saved as Settings saves it.
Scope {
    IpcHandler {
        target: "variants"

        // {<component>: {current, fallback, variants}} as JSON.
        function list(): string {
            const out = {};
            for (const name of SurfaceRegistry.variantComponentNames())
                out[name] = {
                    current: CortetsuConfig.variantFor(name),
                    fallback: SurfaceRegistry.fallbackOf(name),
                    variants: SurfaceRegistry.variantsOf(name)
                };
            return JSON.stringify(out);
        }
        // The variant in use; "" for an unknown component.
        function get(component: string): string {
            return CortetsuConfig.variantFor(component);
        }
        // "refused" for an unknown component or variant, or preferences
        // that are not loaded or are from a newer schema.
        function set(component: string, variant: string): string {
            return CortetsuConfig.setVariant(component, variant) ? "ok" : "refused";
        }
    }
}
