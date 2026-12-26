/** Floating tools for writing on the page. Shown while pen mode is on. */
import React from 'react'
import { Check, Cloud, CloudOff, Eraser, Highlighter, PenTool, Redo2, Undo2, X } from 'lucide-react'
import { INK_COLORS, INK_SIZES, useInkStore, type InkSaveState } from '../../store/inkStore'

const SAVE_LABEL: Record<InkSaveState, string> = {
  saved: 'Ink saved',
  saving: 'Saving ink',
  'device-only': 'Ink is saved on this device only',
  failed: 'Ink could not be saved',
}

const COLOR_NAMES = ['Black', 'Red', 'Blue', 'Green', 'Orange', 'Yellow']
const SIZE_NAMES = ['Thin', 'Medium', 'Thick']

interface PaletteButtonProps extends React.ButtonHTMLAttributes<HTMLButtonElement> {
  label: string
  active?: boolean
}

const PaletteButton: React.FC<PaletteButtonProps> = ({ label, active, children, ...rest }) => (
  <button
    type="button"
    className="ink-palette__button"
    title={label}
    aria-label={label}
    aria-pressed={active}
    {...rest}
  >
    {children}
  </button>
)

export const InkPalette: React.FC = () => {
  const { mode, tool, colors, size, undoStack, redoStack, saveState } = useInkStore()
  const { setMode, setTool, setColor, setSize, undo, redo } = useInkStore.getState()
  if (mode !== 'on') return null

  const activeColor = tool === 'eraser' ? null : colors[tool]
  const unsaved = saveState === 'device-only' || saveState === 'failed'

  return (
    <div className="ink-palette" role="toolbar" aria-label="Pen tools" data-testid="ink-palette">
      <PaletteButton label="Pen" active={tool === 'pen'} onClick={() => setTool('pen')}>
        <PenTool className="w-5 h-5" />
      </PaletteButton>
      <PaletteButton label="Highlighter" active={tool === 'highlighter'} onClick={() => setTool('highlighter')}>
        <Highlighter className="w-5 h-5" />
      </PaletteButton>
      <PaletteButton label="Eraser" active={tool === 'eraser'} onClick={() => setTool('eraser')}>
        <Eraser className="w-5 h-5" />
      </PaletteButton>
      <PaletteButton label="Close pen tools" onClick={() => setMode('off')}>
        <X className="w-5 h-5" />
      </PaletteButton>
      <PaletteButton label="Undo" disabled={!undoStack.length} onClick={undo}>
        <Undo2 className="w-5 h-5" />
      </PaletteButton>
      <PaletteButton label="Redo" disabled={!redoStack.length} onClick={redo}>
        <Redo2 className="w-5 h-5" />
      </PaletteButton>
      {INK_COLORS.map((color, i) => (
        <PaletteButton
          key={color}
          label={`${COLOR_NAMES[i]} ink`}
          active={activeColor === color}
          onClick={() => setColor(color)}
        >
          <span className="ink-palette__swatch" style={{ background: color }}>
            {activeColor === color && <Check className="w-4 h-4" color="#fff" strokeWidth={3} />}
          </span>
        </PaletteButton>
      ))}
      {INK_SIZES.map((s, i) => (
        <PaletteButton key={s} label={`${SIZE_NAMES[i]} line`} active={size === s} onClick={() => setSize(s)}>
          <span className="ink-palette__dot" style={{ width: s * 2 + 2, height: s * 2 + 2 }} />
        </PaletteButton>
      ))}
      <span
        className="ink-palette__status"
        role="status"
        title={SAVE_LABEL[saveState]}
        aria-label={SAVE_LABEL[saveState]}
      >
        {unsaved ? <CloudOff className="w-4 h-4" /> : <Cloud className="w-4 h-4" />}
      </span>
    </div>
  )
}
