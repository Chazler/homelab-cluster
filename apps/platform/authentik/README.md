# Authentik

The chart expects a site-specific ConfigMap named `authentik-forward-auth`
in the `authentik` namespace. Provision it before starting the server and
worker. It must carry the label `goauthentik.io/blueprint: "true"` and a
`forward-auth.yaml` key containing the complete Authentik blueprint.
Keep its providers, application bindings and shared proxy outpost together.
An incomplete provider list can remove access to existing routes.

Check the ConfigMap exists before rollout and verify both allowed and denied
requests to protected routes afterwards. Leave the public portfolio route
unlabelled.
