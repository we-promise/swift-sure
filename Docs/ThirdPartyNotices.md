# Third-party notices

## Paper Shaders: Mesh Gradient

`App/Features/Setup/SureSkyRenderer.swift` contains a Metal port of the Mesh
Gradient fragment shader from Paper Shaders
(https://github.com/paper-design/shaders,
`packages/shaders/src/shaders/mesh-gradient.ts`).

Licensed under the Apache License, Version 2.0:
https://www.apache.org/licenses/LICENSE-2.0

Changes from the original: translated from GLSL to Metal Shading Language, the
object box is the whole view, grain follows points rather than the box, and
the output is opaque.
