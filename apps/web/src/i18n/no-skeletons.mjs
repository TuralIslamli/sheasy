// In the browser bundle this stands in for the part of the ICU parser that reads
// skeletons, `{x, number, ::…}` (next.config.mjs, TECH-167). Our messages have none
// (messages.test.ts); one that has shows as an invalid message.
const unsupported = () => {
  throw new Error('ICU skeletons are not in the bundle, see next.config.mjs');
};
export {
  unsupported as parseNumberSkeleton,
  unsupported as parseNumberSkeletonFromString,
  unsupported as parseDateTimeSkeleton,
  unsupported as getBestPattern,
};
