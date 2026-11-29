# CRYPTEX Purple Theme Update

This source package applies a light-first purple design system and includes a Light/Dark switch in the authenticated application header. The selected theme is stored in the browser as `cryptex-theme`.

## Updated areas
- Shared layout, sidebar, navigation and header
- Dashboard cards, tables, charts and data labels
- Customer Management tables, forms and modal
- Customer KYC forms, status badges and review queue
- AML Monitoring page styling
- Login/Register page
- AI Chatbot window, launcher, messages and evidence tables

## Run locally
1. Unzip the project.
2. Copy `.env.example` to `.env.local` and fill in the Supabase public URL and anon key for your project. Never commit `.env.local`.
3. Run `npm ci`.
4. Run `npm run dev`.
5. Sign in and use the Light/Dark control in the top bar to switch themes.

The package intentionally excludes `.env.local`, Git history, `node_modules`, build output and Supabase CLI temporary state. Database schema and access policies are not changed by this UI update.
