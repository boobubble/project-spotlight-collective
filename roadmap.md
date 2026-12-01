# Roadmap

- [x] Load security scan results and fix the selected issues
  - [x] RLS tautology on `profiles` — replaced `USING (true)` with a scoped predicate (own profile, staff, shared room, DM partner); verified with a live test and a re-scan
  - [x] Leaked-password protection (`password_hibp_enabled`) — reported to the user; must be switched on by hand in the Supabase dashboard, cannot be changed from here
- [x] Check the reported TypeScript errors against this project — none of them come from this codebase (`src/App.tsx`, `src/main.tsx`, `src/pages/*` do not exist; `src/lib/utils.ts` line 2 is an import; `PropsWithChildren` appears nowhere; build is clean)
