/* `next/dynamic` for the bundled iOS web app (ios-web/): the same lazy loading with React.lazy. */
import { lazy, Suspense, type ComponentType } from "react";

type Loader<P> = () => Promise<ComponentType<P> | { default: ComponentType<P> }>;
type Options = { loading?: ComponentType; ssr?: boolean };

export default function dynamic<P extends object>(loader: Loader<P>, options: Options = {}): ComponentType<P> {
  const Lazy = lazy(async () => {
    const mod = await loader();
    return { default: "default" in mod ? mod.default : mod };
  });
  const Loading = options.loading;
  return function Dynamic(props: P) {
    return <Suspense fallback={Loading ? <Loading /> : null}><Lazy {...props} /></Suspense>;
  };
}
