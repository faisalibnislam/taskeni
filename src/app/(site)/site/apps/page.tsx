import { permanentRedirect } from "next/navigation";

/* taskeni.app/apps: the apps live on the download page. */
export default function AppsPage() {
  permanentRedirect("/download");
}
