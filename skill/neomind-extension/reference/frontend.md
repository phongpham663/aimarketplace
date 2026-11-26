# HeraMind Dashboard Components

Read `EXTENSION_FRONTEND_DESIGN_GUIDE.md` in the `AIMarketPlace` root for the component and Vite templates, theme tokens, and `configSchema` examples. Build a UMD bundle and keep React, ReactDOM, and `react/jsx-runtime` external because the host provides them. The upstream `e7dc399` change documented why externalizing the JSX runtime matters.

## Component Identity

In `extensions/<id>/frontend/frontend.json`, set the package ID, bundle entrypoint, and component exports. For example:

```json
{
  "id": "my-extension",
  "version": "0.1.0",
  "entrypoint": "my-extension-components.umd.cjs",
  "components": [
    {
      "name": "MyCard",
      "type": "card",
      "displayName": "My Card",
      "description": "Shows extension data",
      "defaultSize": { "width": 340, "height": 320 }
    }
  ]
}
```

`frontend.json` `type` is a category. Preserve existing export names and the packaged `frontend.components[].type` registry IDs, which are used by saved dashboards. Do not change an ID just to change a label. Use `forwardRef`, scoped CSS, and host theme tokens; include loading, empty, and error states.

## Commands

Call the extension by package ID, not by component ID. Prefer the host's API integration. If using the raw HTTP API directly, HeraMind's browser auth keys are `heramind_token` in local storage and `heramind_token_session` in session storage. Check the HTTP status and success flag. In `POST /api/extensions/{id}/command`, a successful raw response has its command payload at `data.result`; `data` itself contains operation metadata as well.

## Build and Test

From `AIMarketPlace`:

```bash
./build.sh --single my-extension
```

This builds the frontend and packs it into a `.nep` in `dist/heramind/packages/`. When using `--skip-frontend`, make sure the matching UMD entrypoint is already in `frontend/dist/`. Upload the package in HeraMind and check the card on an actual dashboard in both themes. If the card is missing, check the entrypoint, exports, and collisions in the packaged registry IDs. If the marketplace entry is missing, check the generated snapshot URL and metadata instead of editing source download links.
