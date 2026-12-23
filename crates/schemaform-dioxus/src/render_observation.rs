use schemaform::InstanceIdentity;

/// Lifecycle events used by the browser suite to distinguish rerenders from remounts.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub enum RenderEvent {
    /// The renderer ran, possibly for an already mounted node.
    RendererEntered,
    /// The component initialized its lifecycle hook.
    Mounted,
    /// The component's scope was dropped.
    Dropped,
}

/// The role of the observed node in the rendered form.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub enum RenderNodeKind {
    /// An individual field editor.
    Control,
    /// A structural or presentation node, such as a group or text block.
    StaticLayout,
    /// A container for repeated items.
    Collection,
    /// A fallback for a node without a supported renderer.
    Unsupported,
}

/// A lifecycle event tied to both a form instance and its rendered element.
#[derive(Clone, Debug, PartialEq, Eq)]
#[non_exhaustive]
pub struct RenderObservation {
    /// What happened to the node.
    pub event: RenderEvent,
    /// The form engine's identity for this node instance.
    pub identity: InstanceIdentity,
    /// Which renderer category handled the node.
    pub node_kind: RenderNodeKind,
    /// The element ID used to correlate the event with the browser DOM.
    pub dom_id: String,
}

/// Receives node lifecycle events during browser tests.
pub trait RenderObserver {
    /// Records a single event as it occurs.
    fn observe(&self, observation: RenderObservation);
}
