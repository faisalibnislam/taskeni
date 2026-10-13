import AppEntry from "@/app-view/AppEntry";

/* Every app route (/home, /boards, /b/:id, /settings/:tab, …) renders the same client app;
   it reads the path itself, so navigation between screens never round-trips to the server. */
export default function AppPage() {
  return <AppEntry />;
}
