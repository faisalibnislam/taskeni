import { notFound } from "next/navigation";

/* Unknown taskeni.app paths stop here, instead of falling through to the app's catch-all route. */
export default function Missing() {
  notFound();
}
