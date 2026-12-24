/* Taskeni Design System 2.0 — ported from the Claude Design project.
   `DS` mirrors the prototype's window.TaskeniDesignSystem_32148e namespace. */
import { Button } from './buttons/Button.jsx';
import { IconButton } from './buttons/IconButton.jsx';
import { TaskEvent, OverflowIndicator, CalendarCell } from './calendar/CalendarCell.jsx';
import { DataTable } from './data/DataTable.jsx';
import { TaskListRow } from './data/TaskListRow.jsx';
import { EmptyState } from './feedback/EmptyState.jsx';
import { ErrorState } from './feedback/ErrorState.jsx';
import { PermissionMessage } from './feedback/PermissionMessage.jsx';
import { SkeletonKeyframes, Skeleton, SkeletonCard } from './feedback/Skeleton.jsx';
import { SpinKeyframes, Spinner } from './feedback/Spinner.jsx';
import { Checkbox } from './forms/Checkbox.jsx';
import { DateField, DatePicker } from './forms/DatePicker.jsx';
import { FieldMessage } from './forms/FieldMessage.jsx';
import { fieldShellSizes, fieldShellStyle, Input } from './forms/Input.jsx';
import { MultiSelect } from './forms/MultiSelect.jsx';
import { SearchField } from './forms/SearchField.jsx';
import { SegmentedControl } from './forms/SegmentedControl.jsx';
import { menuPanelStyle, menuItemStyle, Select } from './forms/Select.jsx';
import { Switch } from './forms/Switch.jsx';
import { Textarea } from './forms/Textarea.jsx';
import { TimePicker } from './forms/TimePicker.jsx';
import { ICONS, ICON_NAMES, Icon } from './icon/Icon.jsx';
import { BoardIcon } from './icon/BoardIcon.jsx';
import { BoardLookPicker } from './forms/BoardLookPicker.jsx';
import { CommandSearch } from './menus/CommandSearch.jsx';
import { DropdownMenu } from './menus/DropdownMenu.jsx';
import { ContextMenu } from './menus/ContextMenu.jsx';
import { Floating } from './overlays/Floating.jsx';
import { ContextMenuHost, joinGroups, writeClipboard } from './menus/ContextMenuHost.jsx';
import { DueDateBadge } from './metadata/DueDateBadge.jsx';
import { PriorityBadge } from './metadata/PriorityBadge.jsx';
import { RecurrenceIndicator } from './metadata/RecurrenceIndicator.jsx';
import { Tag } from './metadata/Tag.jsx';
import { MobileNav } from './navigation/MobileNav.jsx';
import { SideNav } from './navigation/SideNav.jsx';
import { Tabs } from './navigation/Tabs.jsx';
import { ViewSwitcher } from './navigation/ViewSwitcher.jsx';
import { Dialog } from './overlays/Dialog.jsx';
import { Drawer } from './overlays/Drawer.jsx';
import { Popover } from './overlays/Popover.jsx';
import { Toast, ToastStack } from './overlays/Toast.jsx';
import { Tooltip } from './overlays/Tooltip.jsx';
import { InfoTip } from './overlays/InfoTip.jsx';
import { initialsFrom, Avatar } from './people/Avatar.jsx';
import { AvatarGroup } from './people/AvatarGroup.jsx';
import { MemberPicker } from './people/MemberPicker.jsx';
import { AttachmentTile } from './task/AttachmentTile.jsx';
import { BoardColumn } from './task/BoardColumn.jsx';
import { Checklist } from './task/Checklist.jsx';
import { Comment, CommentThread } from './task/CommentThread.jsx';
import { EditableDescription } from './task/EditableDescription.jsx';
import { FilePreviewOverlay } from './task/FilePreviewOverlay.jsx';
import { MentionSuggest } from './task/MentionSuggest.jsx';
import { ProgressBar, ProgressRing } from './task/ProgressBar.jsx';
import { PropertyRow } from './task/PropertyRow.jsx';
import { TaskCard } from './task/TaskCard.jsx';

export {
  Button,
  IconButton,
  TaskEvent,
  OverflowIndicator,
  CalendarCell,
  DataTable,
  TaskListRow,
  EmptyState,
  ErrorState,
  PermissionMessage,
  SkeletonKeyframes,
  Skeleton,
  SkeletonCard,
  SpinKeyframes,
  Spinner,
  Checkbox,
  DateField,
  DatePicker,
  FieldMessage,
  fieldShellSizes,
  fieldShellStyle,
  Input,
  MultiSelect,
  SearchField,
  SegmentedControl,
  menuPanelStyle,
  menuItemStyle,
  Select,
  Switch,
  Textarea,
  TimePicker,
  ICONS,
  ICON_NAMES,
  Icon,
  BoardIcon,
  BoardLookPicker,
  CommandSearch,
  DropdownMenu,
  ContextMenu,
  Floating,
  ContextMenuHost,
  joinGroups,
  writeClipboard,
  DueDateBadge,
  PriorityBadge,
  RecurrenceIndicator,
  Tag,
  MobileNav,
  SideNav,
  Tabs,
  ViewSwitcher,
  Dialog,
  Drawer,
  Popover,
  Toast,
  ToastStack,
  Tooltip,
  InfoTip,
  initialsFrom,
  Avatar,
  AvatarGroup,
  MemberPicker,
  AttachmentTile,
  BoardColumn,
  Checklist,
  Comment,
  CommentThread,
  EditableDescription,
  FilePreviewOverlay,
  MentionSuggest,
  ProgressBar,
  ProgressRing,
  PropertyRow,
  TaskCard,
};

export const DS = {
  Button,
  IconButton,
  TaskEvent,
  OverflowIndicator,
  CalendarCell,
  DataTable,
  TaskListRow,
  EmptyState,
  ErrorState,
  PermissionMessage,
  SkeletonKeyframes,
  Skeleton,
  SkeletonCard,
  SpinKeyframes,
  Spinner,
  Checkbox,
  DateField,
  DatePicker,
  FieldMessage,
  fieldShellSizes,
  fieldShellStyle,
  Input,
  MultiSelect,
  SearchField,
  SegmentedControl,
  menuPanelStyle,
  menuItemStyle,
  Select,
  Switch,
  Textarea,
  TimePicker,
  ICONS,
  ICON_NAMES,
  Icon,
  BoardIcon,
  BoardLookPicker,
  CommandSearch,
  DropdownMenu,
  ContextMenu,
  Floating,
  ContextMenuHost,
  joinGroups,
  writeClipboard,
  DueDateBadge,
  PriorityBadge,
  RecurrenceIndicator,
  Tag,
  MobileNav,
  SideNav,
  Tabs,
  ViewSwitcher,
  Dialog,
  Drawer,
  Popover,
  Toast,
  ToastStack,
  Tooltip,
  InfoTip,
  initialsFrom,
  Avatar,
  AvatarGroup,
  MemberPicker,
  AttachmentTile,
  BoardColumn,
  Checklist,
  Comment,
  CommentThread,
  EditableDescription,
  FilePreviewOverlay,
  MentionSuggest,
  ProgressBar,
  ProgressRing,
  PropertyRow,
  TaskCard,
};
