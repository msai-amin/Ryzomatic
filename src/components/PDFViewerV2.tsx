/**
 * PDFViewerV2 - New PDF Viewer using react-pdf-viewer
 * 
 * This component replaces the custom PDF.js implementation with react-pdf-viewer
 * which provides better highlighting support and eliminates coordinate conversion issues.
 */

import React, { useState, useCallback, useEffect, useRef, useMemo, lazy, Suspense } from 'react'
import { Viewer, Worker, DocumentLoadEvent, PageChangeEvent, ZoomEvent, RotateEvent, ScrollMode } from '@react-pdf-viewer/core'
import { highlightPlugin, HighlightArea, RenderHighlightTargetProps, RenderHighlightContentProps, RenderHighlightsProps, SelectionData } from '@react-pdf-viewer/highlight'
import { scrollModePlugin } from '@react-pdf-viewer/scroll-mode'
import { zoomPlugin } from '@react-pdf-viewer/zoom'
import { rotatePlugin } from '@react-pdf-viewer/rotate'
import { searchPlugin } from '@react-pdf-viewer/search'
import { pageNavigationPlugin } from '@react-pdf-viewer/page-navigation'

// Import styles
import '@react-pdf-viewer/core/lib/styles/index.css'
import '@react-pdf-viewer/highlight/lib/styles/index.css'
import '@react-pdf-viewer/zoom/lib/styles/index.css'
import '@react-pdf-viewer/search/lib/styles/index.css'
import '@react-pdf-viewer/page-navigation/lib/styles/index.css'

import { useAppStore, Document as DocumentType } from '../store/appStore'
import { highlightService, Highlight as HighlightType } from '../services/highlightService'
import { useTheme } from '../../themes/ThemeProvider'
import { getPDFWorkerSrc, configurePDFWorker } from '../utils/pdfjsConfig'
import { parseTextWithBreaks, TextSegment } from '../utils/readingModeUtils'
import { Eye, BookOpen, FileText, Type, Highlighter, Sparkles, RotateCcw, ChevronLeft, ChevronRight, ChevronsLeft, ChevronsRight, Download, ZoomIn, ZoomOut, RotateCw, Search, Palette, Moon, Sun, Maximize2, StickyNote, Library, Upload, MousePointer, Save, MessageSquare, Lightbulb, X, PenTool, ChevronUp, ChevronDown, Trash2 } from 'lucide-react'
import { ContextMenu, createAIContextMenuOptions } from './ContextMenu'
import { getPDFTextSelectionContext, hasTextSelection } from '../utils/textSelection'
import { notesService } from '../services/notesService'
import { HighlightColorPopover } from './HighlightColorPopover'
import { OCRBanner, OCRStatusBadge } from './OCRStatusBadge'
import { pollOCRStatus, requestOCRProcess } from '../services/ocrService'
import { FEATURES } from '../config/featureFlags'
import { ReadingProgressRing } from './reader/ReadingProgressRing'
import { HighlightManagementPanel } from './HighlightManagementPanel'
import { NotesPanel } from './NotesPanel'
// Lazy-load: ~2,600 LOC modal only mounts when the user opens the library.
const ModernLibraryModal = lazy(() =>
  import('./ModernLibraryModal').then(m => ({ default: m.ModernLibraryModal }))
)
import { DocumentUpload } from './DocumentUpload'
import { TTSControls } from './TTSControls'
import { inkPlugin } from './ink/InkPageLayer'
import { InkPalette } from './ink/InkPalette'
import './ink/ink.css'
import { useInkStore } from '../store/inkStore'

interface PDFViewerV2Props {
  // No props needed - gets document from store
}

export const PDFViewerV2: React.FC<PDFViewerV2Props> = () => {
  const {
    currentDocument,
    pdfViewer,
    typography,
    tts,
    updatePDFViewer,
    updateTypography,
    updateTTS,
    user,
    isRightSidebarOpen,
    setIsRightSidebarOpen,
    setRightSidebarTab,
    setSelectedTextContext,
    setChatMode,
    toggleChat,
    isChatOpen,
    setHasUnsavedChanges,
    addReviewCitation,
    isEditorialMode
  } = useAppStore()

  // 1. Get values from the (now safe) hook
  const { annotationColors } = useTheme()

  // 2. DEFENSIVE CODING:
  // Create a guaranteed array. Even if the hook fails, this falls back to [].
  const safeAnnotationColors = Array.isArray(annotationColors) ? annotationColors : []
  
  // 3. Derive the length safely (0 if empty) - MUST be a primitive number, never undefined
  // CRITICAL: Calculate as primitive immediately to ensure it's always a number
  const safeAnnotationColorsLengthPrimitive = (Array.isArray(safeAnnotationColors) ? safeAnnotationColors.length : 0) || 0
  
  // CRITICAL: Wrap in useMemo to create stable reference for dependency arrays
  const safeAnnotationColorsLength = useMemo(() => {
    return typeof safeAnnotationColorsLengthPrimitive === 'number' ? safeAnnotationColorsLengthPrimitive : 0
  }, [safeAnnotationColorsLengthPrimitive])

  const userId = user?.id ?? null

  // Get document from store
  const document = currentDocument

  // React PDF Viewer License Key (Commercial License)
  // Get from environment variable to remove watermark
  const licenseKey = import.meta.env.VITE_REACT_PDF_VIEWER_LICENSE_KEY || undefined
  
  // Set license key globally (fallback for react-pdf-viewer v3.x)
  useEffect(() => {
    if (licenseKey && typeof window !== 'undefined') {
      // Set global license key for react-pdf-viewer (if supported)
      ;(window as any).reactPdfViewerLicenseKey = licenseKey
    }
  }, [licenseKey])

  // CRITICAL: ALL HOOKS MUST BE CALLED BEFORE ANY EARLY RETURNS
  // This is required by React's Rules of Hooks - hooks must be called in the same order every render
  // Early returns cause hooks to be skipped, which breaks React's internal dependency tracking

  // CRITICAL: Normalize all dependencies to ensure they're never undefined
  // This prevents React's dependency comparison function from accessing .length on undefined
  const normalizedDocumentId = document?.id ?? ''
  const normalizedUserId = userId ?? ''
  
  // CRITICAL: Extract all values to stable primitives FIRST
  // These are guaranteed to never be undefined due to ?? and || defaults
  // Use these directly in dependency arrays - NO intermediate useMemo needed
  const normalizedCurrentPage = (pdfViewer?.currentPage ?? 1) || 1
  const normalizedZoom = (pdfViewer?.zoom ?? 1) || 1
  const normalizedReadingMode = pdfViewer?.readingMode === true ? true : false
  const normalizedDarkMode = pdfViewer?.darkMode === true ? true : false
  const normalizedTextAlign = typography?.textAlign || 'left'
  const normalizedFocusMode = typography?.focusMode === true ? true : false
  const normalizedReadingGuide = typography?.readingGuide === true ? true : false
  
  // CRITICAL: Safe destructuring with defaults - guarantees arrays are always arrays
  // Level 1 Guard: Default document to {} if null/undefined
  // Level 2 Guard: Default pageTexts and cleanedPageTexts to [] if missing
  // This ensures React's dependency comparison never accesses .length on undefined
  const { 
    pageTexts: safePageTexts = [], 
    cleanedPageTexts: safeCleanedPageTexts = [] 
  } = document || {}
  
  // CRITICAL: Use array lengths (primitives) instead of arrays in dependency arrays
  // React's 'co' function crashes when arrays are used in dependency arrays and
  // the previous dependency array is undefined. Use primitive numbers (lengths) instead.
  // CRITICAL: Ensure length is always a number, never undefined
  const pageTextsLengthPrimitive = (Array.isArray(safePageTexts) ? safePageTexts.length : 0) || 0
  const cleanedPageTextsLengthPrimitive = (Array.isArray(safeCleanedPageTexts) ? safeCleanedPageTexts.length : 0) || 0
  
  const pageTextsLength = useMemo(() => {
    return typeof pageTextsLengthPrimitive === 'number' ? pageTextsLengthPrimitive : 0
  }, [pageTextsLengthPrimitive]) // Use primitive number, guaranteed to be defined
  
  const cleanedPageTextsLength = useMemo(() => {
    return typeof cleanedPageTextsLengthPrimitive === 'number' ? cleanedPageTextsLengthPrimitive : 0
  }, [cleanedPageTextsLengthPrimitive]) // Use primitive number, guaranteed to be defined
  
  // Normalize arrays to ensure they're always arrays (double safety)
  // CRITICAL: Access arrays from closure, use primitive lengths in dependency arrays
  const normalizedPageTexts = useMemo(() => {
    return Array.isArray(safePageTexts) ? safePageTexts : []
  }, [pageTextsLength]) // Use length (number) instead of array
  
  const normalizedCleanedPageTexts = useMemo(() => {
    return Array.isArray(safeCleanedPageTexts) ? safeCleanedPageTexts : []
  }, [cleanedPageTextsLength]) // Use length (number) instead of array

  // State declarations (MUST be before early returns per React hooks rules)
  const [highlights, setHighlights] = useState<HighlightType[]>([])
  // Ref to store highlights for use in plugin render functions (avoids recreating plugin on every highlight change)
  const highlightsRef = useRef<HighlightType[]>([])
  // CRITICAL: Ensure safeAnnotationColors is always an array before accessing [0]
  // This prevents undefined access during initial render when useMemo hasn't run yet
  const initialColor = Array.isArray(safeAnnotationColors) && safeAnnotationColors.length > 0 
    ? safeAnnotationColors[0]?.id || 'yellow'
    : 'yellow'
  const initialColorHex = Array.isArray(safeAnnotationColors) && safeAnnotationColors.length > 0
    ? (safeAnnotationColors[0] as any)?.color || '#ffeb3b'
    : '#ffeb3b'
  const [currentHighlightColor, setCurrentHighlightColor] = useState(initialColor)
  const [currentHighlightColorHex, setCurrentHighlightColorHex] = useState(initialColorHex)
  const [showHighlightColorPopover, setShowHighlightColorPopover] = useState(false)
  const highlightColorButtonRef = useRef<HTMLButtonElement>(null)
  const [numPages, setNumPages] = useState<number>(document?.totalPages || 0)
  
  // CRITICAL: Normalize numPages after it's declared
  const normalizedNumPages = useMemo(() => {
    return typeof numPages === 'number' && numPages > 0 ? numPages : 0
  }, [numPages])
  
  const [currentParagraphIndex, setCurrentParagraphIndex] = useState<number | null>(null)
  
  const currentParagraphIndexRef = useRef<number | null>(null)
  const isUpdatingParagraphRef = useRef<boolean>(false)
  const [contextMenu, setContextMenu] = useState<{ x: number; y: number } | null>(null)
  const [isPDFjsReady, setIsPDFjsReady] = useState(false)
  const [ocrStatus, setOcrStatus] = useState(document?.ocrStatus || 'not_needed')
  const [ocrError, setOcrError] = useState<string | undefined>()
  const [ocrCanRetry, setOcrCanRetry] = useState(false)
  const [showHighlightPanel, setShowHighlightPanel] = useState(false)
  const [showLibrary, setShowLibrary] = useState(false)
  const [showUpload, setShowUpload] = useState(false)
  const [isFullscreen, setIsFullscreen] = useState(false)
  const [isHeaderCollapsed, setIsHeaderCollapsed] = useState(isEditorialMode)
  const pollingIntervalRef = useRef<NodeJS.Timeout | null>(null)

  // Sync header collapsed state with editorial mode
  useEffect(() => {
    setIsHeaderCollapsed(isEditorialMode)
  }, [isEditorialMode])
  const [selectionEnabled, setSelectionEnabled] = useState(true)

  // CRITICAL: Update color state when safeAnnotationColors changes
  // This ensures colors are updated if they're loaded asynchronously
  // CRITICAL: Access safeAnnotationColors from closure, use safeAnnotationColorsLength (primitive) in dependency array
  useEffect(() => {
    // Access safeAnnotationColors from closure - it's guaranteed to be an array
    if (Array.isArray(safeAnnotationColors) && safeAnnotationColors.length > 0) {
      const firstColor = safeAnnotationColors[0]
      if (firstColor?.id && firstColor.id !== currentHighlightColor) {
        setCurrentHighlightColor(firstColor.id)
      }
      const colorHex = (firstColor as any)?.color || '#ffeb3b'
      if (colorHex !== currentHighlightColorHex) {
        setCurrentHighlightColorHex(colorHex)
      }
    }
  }, [safeAnnotationColorsLength, currentHighlightColor, currentHighlightColorHex]) // Use length (number) instead of array - safeAnnotationColors accessed from closure

  // Highlight words in PDF viewer's text layer (when not in reading mode)
  useEffect(() => {
    // Only highlight in PDF viewer mode, not reading mode (reading mode has its own highlighting)
    if (normalizedReadingMode) {
      return
    }

    // Use global document object (not the component's document prop)
    // TypeScript workaround: window.document is typed as Document, but we need the DOM Document type
    const globalDoc = typeof window !== 'undefined' && window.document ? (window.document as any as Document) : null
    if (!globalDoc) {
      return
    }

    // Only highlight if word tracking is enabled and we have a current word index
    if (!tts.highlightCurrentWord || tts.currentWordIndex === null || tts.currentWordIndex === undefined) {
      // Remove all highlights
      const textLayers = (globalDoc as any).querySelectorAll('.rpv-core__text-layer')
      textLayers.forEach((layer: Element) => {
        const spans = layer.querySelectorAll('span[data-tts-highlight]')
        spans.forEach(span => {
          const spanEl = span as HTMLElement
          spanEl.removeAttribute('data-tts-highlight')
          spanEl.style.backgroundColor = ''
          spanEl.style.borderRadius = ''
          spanEl.style.padding = ''
        })
      })
      return
    }

    // Find text layer for current page
    // react-pdf-viewer uses data-page-number attribute on the inner-page div
    const currentPage = normalizedCurrentPage
    
    // Try multiple selectors to find the page container
    let pageContainer = (globalDoc as any).querySelector(`[data-page-number="${currentPage}"]`)
    if (!pageContainer) {
      // Try finding by rpv-core__inner-page and check data-page-number
      const allPages = (globalDoc as any).querySelectorAll('.rpv-core__inner-page')
      for (let i = 0; i < allPages.length; i++) {
        const page = allPages[i] as HTMLElement
        const pageNum = page.getAttribute('data-page-number')
        if (pageNum && parseInt(pageNum, 10) === currentPage) {
          pageContainer = page
          break
        }
      }
    }
    
    // If still not found, try to find the visible page by checking which text layer is in viewport
    if (!pageContainer) {
      const allTextLayers = (globalDoc as any).querySelectorAll('.rpv-core__text-layer')
      for (let i = 0; i < allTextLayers.length; i++) {
        const layer = allTextLayers[i] as HTMLElement
        const rect = layer.getBoundingClientRect()
        // Check if this layer is visible in the viewport
        if (rect.top < window.innerHeight && rect.bottom > 0) {
          pageContainer = layer.closest('.rpv-core__inner-page') || layer.parentElement
          if (pageContainer) break
        }
      }
    }
    
    if (!pageContainer) {
      console.log('🔍 PDFViewerV2: Word highlighting - Page container not found', {
        currentPage,
        normalizedCurrentPage,
        highlightCurrentWord: tts.highlightCurrentWord,
        currentWordIndex: tts.currentWordIndex
      })
      return
    }

    const textLayer = pageContainer.querySelector('.rpv-core__text-layer')
    if (!textLayer) {
      console.log('🔍 PDFViewerV2: Word highlighting - Text layer not found', {
        currentPage,
        hasPageContainer: !!pageContainer
      })
      return
    }

    // Get all text spans on this page
    const spans = Array.from(textLayer.querySelectorAll('span.rpv-core__text-layer-text'))
    
    if (spans.length === 0) {
      console.log('🔍 PDFViewerV2: Word highlighting - No text spans found', {
        currentPage,
        hasTextLayer: !!textLayer
      })
      return
    }
    
    // Count words across all spans to find the matching one
    // Use the word index directly from TTS (which is calculated from pageTexts)
    // and match it to the PDF text layer by counting words in the same way
    let wordCount = 0
    let targetSpan: HTMLElement | null = null
    
    // First, try to use pageTexts to verify the word index is valid
    const pageText = document?.pageTexts?.[currentPage - 1] || ''
    let targetWordPosition = tts.currentWordIndex
    
    // If we have pageText, use it to get the target word for better matching
    if (pageText && tts.currentWordIndex !== null && tts.currentWordIndex >= 0) {
      const pageTextWords = pageText.split(/\s+/).filter(w => w.length > 0)
      if (tts.currentWordIndex < pageTextWords.length) {
        const targetWord = pageTextWords[tts.currentWordIndex]
        
        // Reconstruct PDF text to find matching word position
        const pdfText = Array.from(spans).map(span => (span as HTMLElement).textContent || '').join(' ')
        const pdfWords = pdfText.split(/\s+/).filter(w => w.length > 0)
        
        // Try to find the word at the expected position or nearby
        if (targetWordPosition < pdfWords.length) {
          // Check if word at expected position matches
          const normalizedTargetWord = targetWord.replace(/[^\w]/g, '').toLowerCase()
          const normalizedPdfWord = pdfWords[targetWordPosition].replace(/[^\w]/g, '').toLowerCase()
          
          if (normalizedPdfWord !== normalizedTargetWord) {
            // Search nearby positions (±5 words) for better alignment
            let found = false
            for (let offset = -5; offset <= 5 && !found; offset++) {
              const checkIndex = targetWordPosition + offset
              if (checkIndex >= 0 && checkIndex < pdfWords.length) {
                const normalizedCheckWord = pdfWords[checkIndex].replace(/[^\w]/g, '').toLowerCase()
                if (normalizedCheckWord === normalizedTargetWord) {
                  targetWordPosition = checkIndex
                  found = true
                }
              }
            }
          }
        }
      }
    }
    
    // Now find which span contains the word at targetWordPosition
    for (const span of spans) {
      const text = (span as HTMLElement).textContent || ''
      // Use same splitting logic: split by whitespace, filter empty
      const words = text.trim().split(/\s+/).filter(w => w.length > 0)
      
      // Check if the target word position falls within this span's words
      if (targetWordPosition !== null && 
          targetWordPosition >= wordCount && 
          targetWordPosition < wordCount + words.length) {
        targetSpan = span as HTMLElement
        break
      }
      
      wordCount += words.length
    }

    // Remove previous highlights
    spans.forEach(span => {
      const spanEl = span as HTMLElement
      spanEl.removeAttribute('data-tts-highlight')
      spanEl.style.backgroundColor = ''
      spanEl.style.borderRadius = ''
      spanEl.style.padding = ''
    })

    // Add highlight to target span
    if (targetSpan) {
      targetSpan.setAttribute('data-tts-highlight', 'true')
      // Use !important via setProperty to override any CSS rules
      targetSpan.style.setProperty('background-color', 'rgba(255, 235, 59, 0.7)', 'important') // Brighter yellow highlight
      targetSpan.style.setProperty('border-radius', '3px', 'important')
      targetSpan.style.setProperty('padding', '2px 3px', 'important')
      targetSpan.style.setProperty('transition', 'background-color 0.2s ease', 'important')
      targetSpan.style.setProperty('box-shadow', '0 0 4px rgba(255, 235, 59, 0.6)', 'important') // Add glow effect
      targetSpan.style.setProperty('z-index', '10', 'important') // Ensure it's above other elements
      
      // Scroll into view if needed
      targetSpan.scrollIntoView({ behavior: 'smooth', block: 'center', inline: 'nearest' })
      
      console.log('🔍 PDFViewerV2: Word highlighted', {
        currentPage,
        currentWordIndex: tts.currentWordIndex,
        wordCount,
        targetSpanText: targetSpan.textContent?.substring(0, 50)
      })
    } else {
      // Calculate totals for debugging
      const pdfText = Array.from(spans).map(span => (span as HTMLElement).textContent || '').join(' ')
      const pdfWords = pdfText.split(/\s+/).filter(w => w.length > 0)
      const pageTextWords = pageText ? pageText.split(/\s+/).filter(w => w.length > 0) : []
      
      console.log('🔍 PDFViewerV2: Word highlighting - Target span not found', {
        currentPage,
        currentWordIndex: tts.currentWordIndex,
        totalWordCount: wordCount,
        spansCount: spans.length,
        targetWordPosition,
        pageTextWordsCount: pageTextWords.length,
        pdfWordsCount: pdfWords.length,
        hasPageText: !!pageText
      })
    }
  }, [tts.currentWordIndex, tts.highlightCurrentWord, normalizedCurrentPage, normalizedReadingMode, document?.pageTexts])

  // Log component mount
  console.log('🔍 PDFViewerV2: Component rendering', {
    hasDocument: !!document,
    hasPdfData: !!document?.pdfData,
    isPDFjsReady,
    documentId: document?.id
  })

  // Ensure PDF.js is initialized before rendering Worker
  // CRITICAL: react-pdf-viewer's Worker component accesses PDF.js directly
  // We need to ensure GlobalWorkerOptions exists on the PDF.js instance it uses
  // NOTE: This useEffect MUST run before any early returns, so it's placed here
  useEffect(() => {
    console.log('🔍 PDFViewerV2: useEffect for PDF.js initialization started', {
      hasDocument: !!document,
      hasPdfData: !!document?.pdfData
    })
    
    const ensurePDFjs = async () => {
      try {
        console.log('🔍 PDFViewerV2: Starting PDF.js import...')
        
        let pdfjsLib: any
        
        // CRITICAL: Use globalThis.pdfjsLib if it exists (set in main.tsx)
        // This avoids Vite bundling issues with dynamic imports
        if (typeof globalThis !== 'undefined' && (globalThis as any).pdfjsLib) {
          pdfjsLib = (globalThis as any).pdfjsLib
          console.log('📚 PDFViewerV2: Using globalThis.pdfjsLib', {
            hasGlobalWorkerOptions: !!pdfjsLib?.GlobalWorkerOptions,
            hasGetDocument: !!pdfjsLib?.getDocument,
            libKeys: pdfjsLib ? Object.keys(pdfjsLib).slice(0, 10) : []
          })
        } else {
          // Fallback: Try dynamic import if globalThis.pdfjsLib doesn't exist
          console.log('📚 PDFViewerV2: globalThis.pdfjsLib not found, trying dynamic import...')
          const pdfjsModule = await import('pdfjs-dist')
          pdfjsLib = pdfjsModule.default || pdfjsModule
          
          // Set as globalThis for future use
          if (typeof globalThis !== 'undefined') {
            ;(globalThis as any).pdfjsLib = pdfjsLib
          }
        }
        
        console.log('📚 PDFViewerV2: PDF.js imported', {
          hasLib: !!pdfjsLib,
          hasGlobalWorkerOptions: !!pdfjsLib?.GlobalWorkerOptions,
          libKeys: pdfjsLib ? Object.keys(pdfjsLib).slice(0, 10) : [],
          hasGetDocument: !!pdfjsLib?.getDocument
        })
        
        // Set as globalThis.pdfjsLib for consistency
        if (typeof globalThis !== 'undefined') {
          ;(globalThis as any).pdfjsLib = pdfjsLib
        }
        
        // Check if globalThis.pdfjsLib already exists (from main.tsx) and use it if it's the same
        if (typeof globalThis !== 'undefined' && (globalThis as any).pdfjsLib) {
          const existingLib = (globalThis as any).pdfjsLib
          console.log('📚 PDFViewerV2: Found existing globalThis.pdfjsLib', {
            hasGlobalWorkerOptions: !!existingLib?.GlobalWorkerOptions,
            workerSrc: existingLib?.GlobalWorkerOptions?.workerSrc,
            isSameInstance: existingLib === pdfjsLib
          })
          
          // Use existing if it has GlobalWorkerOptions configured
          if (existingLib?.GlobalWorkerOptions?.workerSrc) {
            console.log('✅ PDFViewerV2: Using existing PDF.js instance')
            
            // CRITICAL: react-pdf-viewer's Worker uses require('pdfjs-dist') which gets transpiled to ES module import
            // The dynamic import returns an empty object in Vite, so we can't configure it that way
            // Instead, we rely on the fact that globalThis.pdfjsLib is already configured
            // and hope that react-pdf-viewer will use the same instance or that the Worker
            // component will accept the workerUrl prop and configure it itself
            // 
            // Actually, looking at the Worker component source, it tries to set:
            // PdfJsApi__namespace.GlobalWorkerOptions.workerSrc = workerUrl
            // So it expects GlobalWorkerOptions to exist on the module it imports
            // 
            // Since the dynamic import returns empty, we need to ensure the module is configured
            // before react-pdf-viewer imports it. The best way is to ensure main.tsx configured it,
            // which it should have. But if react-pdf-viewer imports a different instance, we're stuck.
            //
            // Let's try a different approach: use the workerUrl prop on Worker component
            // and hope it can configure the module itself, OR accept that we can't configure
            // the module and let the Worker component handle it (it might create GlobalWorkerOptions
            // if it doesn't exist)
            
            console.log('✅ PDFViewerV2: Using existing PDF.js instance (globalThis.pdfjsLib)')
            console.log('📚 PDFViewerV2: Note - react-pdf-viewer Worker will use its own pdfjs-dist import')
            console.log('📚 PDFViewerV2: Worker component should handle GlobalWorkerOptions configuration via workerUrl prop')
            
            setIsPDFjsReady(true)
            return
          } else if (existingLib?.GlobalWorkerOptions) {
            // Configure worker if not set
            console.log('📚 PDFViewerV2: Configuring worker on existing instance...')
            configurePDFWorker(existingLib)
            if (existingLib.GlobalWorkerOptions.workerSrc) {
              console.log('✅ PDFViewerV2: Configured existing PDF.js instance', {
                workerSrc: existingLib.GlobalWorkerOptions.workerSrc
              })
              
              // Also configure the module for react-pdf-viewer
              try {
                const pdfjsModule = await import('pdfjs-dist')
                const moduleLib = pdfjsModule.default || pdfjsModule
                if (moduleLib?.GlobalWorkerOptions) {
                  moduleLib.GlobalWorkerOptions.workerSrc = existingLib.GlobalWorkerOptions.workerSrc
                }
                if (pdfjsModule.default?.GlobalWorkerOptions) {
                  pdfjsModule.default.GlobalWorkerOptions.workerSrc = existingLib.GlobalWorkerOptions.workerSrc
                }
                if (pdfjsModule.GlobalWorkerOptions) {
                  pdfjsModule.GlobalWorkerOptions.workerSrc = existingLib.GlobalWorkerOptions.workerSrc
                }
              } catch (moduleError) {
                console.warn('⚠️ PDFViewerV2: Failed to configure pdfjs-dist module:', moduleError)
              }
              
              setIsPDFjsReady(true)
              return
            }
          }
        }
        
        // CRITICAL: Ensure GlobalWorkerOptions exists
        // In pdfjs-dist v3.x, GlobalWorkerOptions should always exist
        if (!pdfjsLib) {
          console.error('❌ PDFViewerV2: pdfjsLib is null/undefined after import')
          setIsPDFjsReady(false)
          return
        }
        
        // Check if GlobalWorkerOptions exists
        if (!pdfjsLib.GlobalWorkerOptions) {
          console.error('❌ PDFViewerV2: GlobalWorkerOptions missing from PDF.js library', {
            pdfjsLibKeys: Object.keys(pdfjsLib).slice(0, 20),
            pdfjsLibType: typeof pdfjsLib
          })
          setIsPDFjsReady(false)
          return
        }
        
        // CRITICAL: Ensure GlobalWorkerOptions.workerSrc is set BEFORE Worker component renders
        // react-pdf-viewer's Worker component will try to access this immediately
        if (!pdfjsLib.GlobalWorkerOptions.workerSrc) {
          console.log('📚 PDFViewerV2: Configuring worker...')
          configurePDFWorker(pdfjsLib)
        }
        
        // Verify it was set correctly
        if (!pdfjsLib.GlobalWorkerOptions.workerSrc) {
          console.error('❌ PDFViewerV2: Failed to set workerSrc', {
            hasGlobalWorkerOptions: !!pdfjsLib.GlobalWorkerOptions,
            workerSrc: pdfjsLib.GlobalWorkerOptions.workerSrc
          })
          setIsPDFjsReady(false)
          return
        }
        
        // CRITICAL: Import and configure pdfjs-dist module for react-pdf-viewer
        // react-pdf-viewer's Worker uses require('pdfjs-dist') which gets transpiled to ES module import
        // We need to ensure the module it imports also has GlobalWorkerOptions configured
        const workerSrc = pdfjsLib.GlobalWorkerOptions.workerSrc
        try {
          const pdfjsModule = await import('pdfjs-dist')
          const moduleLib = pdfjsModule.default || pdfjsModule
          
          // Configure the module instance that react-pdf-viewer will import
          if (moduleLib?.GlobalWorkerOptions) {
            moduleLib.GlobalWorkerOptions.workerSrc = workerSrc
            console.log('📚 PDFViewerV2: Configured pdfjs-dist module default export')
          }
          
          // Also configure module exports
          if (pdfjsModule.default?.GlobalWorkerOptions) {
            pdfjsModule.default.GlobalWorkerOptions.workerSrc = workerSrc
          }
          if (pdfjsModule.GlobalWorkerOptions) {
            pdfjsModule.GlobalWorkerOptions.workerSrc = workerSrc
          }
          
          console.log('✅ PDFViewerV2: PDF.js ready', {
            hasGlobalWorkerOptions: !!pdfjsLib.GlobalWorkerOptions,
            workerSrc: pdfjsLib.GlobalWorkerOptions.workerSrc,
            pdfjsVersion: pdfjsLib.version || 'unknown',
            moduleDefaultHasWorkerSrc: !!pdfjsModule.default?.GlobalWorkerOptions?.workerSrc,
            moduleHasWorkerSrc: !!pdfjsModule.GlobalWorkerOptions?.workerSrc,
            moduleLibHasWorkerSrc: !!moduleLib?.GlobalWorkerOptions?.workerSrc
          })
        } catch (moduleError) {
          console.warn('⚠️ PDFViewerV2: Failed to configure pdfjs-dist module:', moduleError)
          console.log('✅ PDFViewerV2: PDF.js ready (using globalThis instance only)', {
            hasGlobalWorkerOptions: !!pdfjsLib.GlobalWorkerOptions,
            workerSrc: pdfjsLib.GlobalWorkerOptions.workerSrc
          })
        }
        
        // --- START HIGH-DPI PATCH ---
        // Apply comprehensive high-DPI patch immediately after loading (before setIsPDFjsReady)
        // This ensures patch is applied BEFORE Viewer component starts rendering
        // Fixes race condition where patch was applied too late
        if (pdfjsLib && pdfjsLib.getDocument && !pdfjsLib._patchedForHighDPI) {
            const dpr = window.devicePixelRatio || 1
            if (dpr > 1) {
                console.log('✅ PDFViewerV2: Applying comprehensive high-DPI patch in ensurePDFjs', { dpr })
                
                // Patch 1: Viewport scale multiplication (forces higher resolution rendering)
                // This makes PDF.js render at native resolution (e.g. 2x on Retina)
                const originalGetDocument = pdfjsLib.getDocument
                pdfjsLib.getDocument = function(params: any) {
                    const loadingTask = originalGetDocument.call(this, params)
                    const originalPromise = loadingTask.promise
                    loadingTask.promise = originalPromise.then((doc: any) => {
                        const originalGetPage = doc.getPage
                        doc.getPage = function(pageIndex: number) {
                            return originalGetPage.call(this, pageIndex).then((page: any) => {
                                if (!page || !page.getViewport || page._viewportPatched) return page
                                
                                // Patch viewport to multiply scale by DPR
                                const originalGetViewport = page.getViewport.bind(page)
                                page.getViewport = function(params: any) {
                                    if (params && typeof params.scale === 'number') {
                                        return originalGetViewport({ ...params, scale: params.scale * dpr })
                                    }
                                    return originalGetViewport(params)
                                }
                                
                                page._viewportPatched = true
                                return page
                            })
                        }
                        return doc
                    })
                    return loadingTask
                }
                
                // Patch 2: MutationObserver to catch canvas elements and ensure proper scaling
                // This is a safety net for any canvases that might not respect the viewport patch
                // Only fixes canvases that are clearly under-resolved (internal resolution < style * DPR)
                if (typeof window !== 'undefined' && window.MutationObserver) {
                    const fixCanvasResolution = (canvas: HTMLCanvasElement) => {
                        if ((canvas as any)._dprFixed) return // Already fixed
                        
                        const rect = canvas.getBoundingClientRect()
                        if (!rect.width || !rect.height) return
                        
                        const styleWidth = rect.width
                        const styleHeight = rect.height
                        const currentWidth = canvas.width
                        const currentHeight = canvas.height
                        const expectedWidth = styleWidth * dpr
                        const expectedHeight = styleHeight * dpr
                        
                        // Only fix if canvas is clearly under-resolved
                        // Allow some tolerance (10%) for rounding differences
                        const tolerance = 0.1
                        if (currentWidth < expectedWidth * (1 - tolerance) || 
                            currentHeight < expectedHeight * (1 - tolerance)) {
                            
                            // Store original style dimensions
                            const originalStyleWidth = canvas.style.width || `${styleWidth}px`
                            const originalStyleHeight = canvas.style.height || `${styleHeight}px`
                            
                            // Set internal resolution to match DPR
                            canvas.width = expectedWidth
                            canvas.height = expectedHeight
                            if (originalStyleWidth) {
                              canvas.style.width = originalStyleWidth
                            }
                            if (originalStyleHeight) {
                              canvas.style.height = originalStyleHeight
                            }
                            
                            // Mark as fixed to prevent re-processing
                            (canvas as any)._dprFixed = true
                            
                            console.log('✅ PDFViewerV2: Fixed canvas resolution', {
                                dpr,
                                original: { width: currentWidth, height: currentHeight },
                                new: { width: canvas.width, height: canvas.height },
                                style: { width: styleWidth, height: styleHeight }
                            })
                            
                            // Trigger re-render by dispatching a resize event
                            // This ensures PDF.js re-renders with the new canvas resolution
                            window.requestAnimationFrame(() => {
                                const event = new Event('resize')
                                window.dispatchEvent(event)
                            })
                        }
                    }
                    
                    const canvasObserver = new MutationObserver((mutations) => {
                        mutations.forEach((mutation) => {
                            mutation.addedNodes.forEach((node) => {
                                if (node instanceof HTMLCanvasElement) {
                                    const canvas = node as HTMLCanvasElement
                                    // Only patch PDF viewer canvases
                                    if (canvas.closest('.pdf-viewer-container') || 
                                        canvas.closest('.rpv-core__canvas-layer')) {
                                        // Use requestAnimationFrame to ensure canvas is fully initialized
                                        requestAnimationFrame(() => {
                                            fixCanvasResolution(canvas)
                                        })
                                    }
                                }
                            })
                        })
                    })
                    
                    // Also check existing canvases
                    const checkExistingCanvases = () => {
                        const canvases = window.document.querySelectorAll('.pdf-viewer-container canvas, .rpv-core__canvas-layer canvas')
                        canvases.forEach((canvas) => {
                            if (canvas instanceof HTMLCanvasElement) {
                                requestAnimationFrame(() => {
                                    fixCanvasResolution(canvas)
                                })
                            }
                        })
                    }
                    
                    // Start observing when DOM is ready
                    if (window.document.body) {
                        canvasObserver.observe(window.document.body, {
                            childList: true,
                            subtree: true
                        })
                        // Check existing canvases immediately
                        setTimeout(checkExistingCanvases, 100)
                    } else {
                        window.addEventListener('DOMContentLoaded', () => {
                            canvasObserver.observe(window.document.body, {
                                childList: true,
                                subtree: true
                            })
                            setTimeout(checkExistingCanvases, 100)
                        })
                    }
                }
                
                pdfjsLib._patchedForHighDPI = true
            }
        }
        // --- END HIGH-DPI PATCH ---
        
        setIsPDFjsReady(true)
      } catch (error) {
        console.error('❌ PDFViewerV2: Failed to ensure PDF.js initialization:', error)
        setIsPDFjsReady(false)
      }
    }
    
    ensurePDFjs()
    // CRITICAL: Only depend on document?.id, not document?.pdfData
    // pdfData is a Blob which is compared by reference, causing infinite loops
    // when new Blob instances are created (even with same content)
  }, [normalizedDocumentId])

  // NOTE: High-DPI patch moved to ensurePDFjs function to fix race condition
  // The patch is now applied BEFORE setIsPDFjsReady(true), ensuring it's active
  // before the Viewer component starts rendering
  
  // Toggle reading mode
  const toggleReadingMode = useCallback(() => {
    updatePDFViewer({ readingMode: !normalizedReadingMode })
  }, [normalizedReadingMode, updatePDFViewer])

  // Toggle dark mode
  const toggleDarkMode = useCallback(() => {
    updatePDFViewer({ darkMode: !normalizedDarkMode })
  }, [normalizedDarkMode, updatePDFViewer])
  
  // Handle context menu
  const handleContextMenu = useCallback((e: React.MouseEvent) => {
    if (hasTextSelection()) {
      e.preventDefault()
      setContextMenu({ x: e.clientX, y: e.clientY })
    }
  }, [])

  // CRITICAL: Normalize highlights to ensure it's always an array
  // MUST be declared before handleDownload which uses it
  // CRITICAL: Use highlights.length (number) instead of highlights (array) in dependency
  // This prevents React's 'co' function from receiving undefined when comparing arrays
  const highlightsLengthPrimitive = (Array.isArray(highlights) ? highlights.length : 0) || 0
  
  const safeHighlights = useMemo(() => {
    return Array.isArray(highlights) ? highlights : []
  }, [highlightsLengthPrimitive]) // Use length (number) instead of array

  // Handle download
  const handleDownload = useCallback(async () => {
    if (!user || !document) return

    try {
      // Download the PDF file
      const pdfLink = window.document.createElement('a')
      pdfLink.href = URL.createObjectURL(new Blob([document.pdfData as BlobPart], { type: 'application/pdf' }))
      pdfLink.download = document.name
      pdfLink.click()

      // Get notes for this document
      const { data: notesData } = await notesService.getNotesForBook(user.id, document.id)
      const notes = notesData || []

      // Create notes file content
      // CRITICAL: Use safeHighlights which is already declared above
      if (notes.length > 0 || safeHighlights.length > 0) {
        let notesContent = `# Notes and Highlights for ${document.name}\n\n`
        notesContent += `Generated on: ${new Date().toLocaleString()}\n\n`
        
        // Add highlights section
        if (safeHighlights.length > 0) {
          notesContent += `## Highlights\n\n`
          safeHighlights.forEach((highlight, idx) => {
            notesContent += `### Highlight ${idx + 1} (Page ${highlight.page_number})\n`
            notesContent += `**Text:** ${highlight.highlighted_text}\n`
            notesContent += `**Color:** ${highlight.color_hex}\n`
            notesContent += `**Date:** ${new Date(highlight.created_at).toLocaleString()}\n\n`
          })
        }

        // Add notes section
        if (notes.length > 0) {
          notesContent += `## Notes\n\n`
          notes.forEach((note, idx) => {
            notesContent += `### Note ${idx + 1} (Page ${note.page_number})\n`
            notesContent += `**Type:** ${note.note_type}\n`
            notesContent += `**Content:**\n${note.content}\n`
            notesContent += `**Date:** ${new Date(note.created_at).toLocaleString()}\n\n`
          })
        }

        // Download notes file
        const notesBlob = new Blob([notesContent], { type: 'text/markdown' })
        const notesLink = window.document.createElement('a')
        notesLink.href = URL.createObjectURL(notesBlob)
        notesLink.download = `${document.name.replace(/\.pdf$/i, '')}-notes-and-highlights.md`
        
        // Trigger download after a small delay to ensure PDF download starts first
        setTimeout(() => {
          notesLink.click()
          URL.revokeObjectURL(notesLink.href)
        }, 500)
      }

      // Clean up PDF blob URL
      URL.revokeObjectURL(pdfLink.href)
    } catch (error) {
      console.error('Error downloading PDF:', error)
      alert('Failed to download PDF. Please try again.')
    }
  }, [user, normalizedDocumentId, highlightsLengthPrimitive]) // Use length (number) instead of array

  // Handle context menu actions
  // CRITICAL: Access normalizedPageTexts from closure, use pageTextsLength (primitive) in dependency array
  const handleClarification = useCallback(() => {
    // Access normalizedPageTexts from closure - it's guaranteed to be an array
    const pageText = normalizedPageTexts[normalizedCurrentPage - 1]
    const context = getPDFTextSelectionContext(normalizedCurrentPage, pageText)
    if (context) {
      setSelectedTextContext(context)
      setChatMode('clarification')
      if (!isChatOpen) {
        toggleChat()
      }
    }
    setContextMenu(null)
  }, [normalizedCurrentPage, pageTextsLength, normalizedDocumentId, setSelectedTextContext, setChatMode, toggleChat, isChatOpen]) // Use length (number) instead of array
  
  const handleFurtherReading = useCallback(() => {
    // Access normalizedPageTexts from closure - it's guaranteed to be an array
    const pageText = normalizedPageTexts[normalizedCurrentPage - 1]
    const context = getPDFTextSelectionContext(normalizedCurrentPage, pageText)
    if (context) {
      setSelectedTextContext(context)
      setChatMode('further-reading')
      if (!isChatOpen) {
        toggleChat()
      }
    }
    setContextMenu(null)
  }, [normalizedCurrentPage, pageTextsLength, normalizedDocumentId, setSelectedTextContext, setChatMode, toggleChat, isChatOpen]) // Use length (number) instead of array
  
  const handleSaveNote = useCallback(async () => {
    // Access normalizedPageTexts from closure - it's guaranteed to be an array
    const pageText = normalizedPageTexts[normalizedCurrentPage - 1]
    const context = getPDFTextSelectionContext(normalizedCurrentPage, pageText)
    if (context && document.id && userId) {
      try {
        await notesService.createNote(
          userId,
          document.id,
          normalizedCurrentPage,
          context.selectedText,
          'freeform',
          undefined,
          false
        )
        console.log('Note saved from selection')
      } catch (error) {
        console.error('Error saving note:', error)
      }
    }
    setContextMenu(null)
  }, [normalizedDocumentId, normalizedUserId, normalizedCurrentPage, pageTextsLength, userId]) // Use length (number) instead of array - document?.id is same as normalizedDocumentId

  const handleIncludeInReview = useCallback(() => {
    // Access normalizedPageTexts from closure - it's guaranteed to be an array
    const pageText = normalizedPageTexts[normalizedCurrentPage - 1]
    const context = getPDFTextSelectionContext(normalizedCurrentPage, pageText)
    if (context && context.selectedText) {
      const citation = `> "${context.selectedText}" (Page ${normalizedCurrentPage})`
      addReviewCitation(citation)
      console.log('Citation added to review')
    }
    setContextMenu(null)
  }, [normalizedCurrentPage, pageTextsLength, addReviewCitation]) // Use length (number) instead of array

  // Sync highlights ref with state
  // CRITICAL: Use array length instead of array reference to prevent React comparison issues
  // React's 'co' function can receive undefined for previous dependency array on first render.
  // Using array.length (a number) instead of the array itself ensures React always receives
  // a primitive value for comparison, preventing 'Cannot read properties of undefined' errors.
  // CRITICAL: safeHighlights is already normalized above, but use length primitive in dependency
  // This ensures React's comparison function never receives arrays, only primitives
  const safeHighlightsLength = useMemo(() => {
    return Array.isArray(safeHighlights) ? safeHighlights.length : 0
  }, [highlightsLengthPrimitive]) // Use length (number) instead of array
  
  useEffect(() => {
    // CRITICAL: Always use safeHighlights from closure, not from dependency array
    // This prevents React's comparison function from receiving undefined
    if (Array.isArray(safeHighlights)) {
      highlightsRef.current = safeHighlights
    } else {
      console.warn('PDFViewerV2: safeHighlights is not an array, defaulting to empty array', {
        safeHighlights,
        type: typeof safeHighlights
      })
      highlightsRef.current = []
    }
  }, [safeHighlightsLength]) // Use length (number) instead of array reference

  // Load handwriting when a document opens
  const inkMode = useInkStore(s => s.mode)
  useEffect(() => {
    if (normalizedDocumentId) void useInkStore.getState().open(normalizedDocumentId, userId)
  }, [normalizedDocumentId, userId])

  // Load highlights when document loads
  // CRITICAL: Use normalizedDocumentId instead of document.id to prevent undefined access
  useEffect(() => {
    const loadHighlights = async () => {
      if (!normalizedDocumentId) return

      try {
        const bookHighlights = await highlightService.getHighlights(normalizedDocumentId, {
          includeOrphaned: true
        })
        // Don't wipe out existing local highlights if backend returns empty (e.g., local dev/no API)
        if (Array.isArray(bookHighlights) && bookHighlights.length > 0) {
          setHighlights(bookHighlights)
          console.log(`Loaded ${bookHighlights.length} highlights from database`)
        } else {
          console.log('Skipping highlight overwrite: backend returned empty; preserving local highlights')
        }
      } catch (error: any) {
        console.warn('Highlights not available:', error)
        // Preserve any locally created highlights instead of clearing
      }
    }

    loadHighlights()
  }, [normalizedDocumentId])

  // Poll for OCR status updates
  // CRITICAL: Use normalizedDocumentId instead of document?.id to prevent undefined access
  useEffect(() => {
    if (!normalizedDocumentId) return
    
    if (ocrStatus === 'processing' || ocrStatus === 'pending') {
      // Start polling for status updates via ocrService
      pollingIntervalRef.current = setInterval(async () => {
        const data = await pollOCRStatus(normalizedDocumentId)
        if (!data) return

        if (data.ocrStatus !== ocrStatus) {
          setOcrStatus(data.ocrStatus)

          // Update error info if failed
          if (data.ocrStatus === 'failed') {
            setOcrError(data.ocrMetadata?.error || 'OCR processing failed')
            setOcrCanRetry(data.ocrMetadata?.canRetry ?? true)
          }

          // Update document content if completed
          if (data.ocrStatus === 'completed' && data.content) {
            console.log('OCR completed successfully, text extracted')
            // TODO: Update document content in store
          }

          // Clear interval if done (completed or failed)
          if (data.ocrStatus !== 'processing' && data.ocrStatus !== 'pending') {
            if (pollingIntervalRef.current) {
              clearInterval(pollingIntervalRef.current)
              pollingIntervalRef.current = null
            }
          }
        }
      }, 3000) // Poll every 3 seconds

      // Cleanup interval on unmount or status change
      return () => {
        if (pollingIntervalRef.current) {
          clearInterval(pollingIntervalRef.current)
          pollingIntervalRef.current = null
        }
      }
    }
  }, [ocrStatus, normalizedDocumentId])

  // Handle fullscreen toggle
  const toggleFullscreen = useCallback(() => {
    if (typeof window === 'undefined' || !window.document) return

    if (!isFullscreen) {
      if (window.document.documentElement.requestFullscreen) {
        window.document.documentElement.requestFullscreen()
      }
    } else {
      if (window.document.exitFullscreen) {
        window.document.exitFullscreen()
      }
    }
  }, [isFullscreen])

  // Listen for fullscreen changes
  useEffect(() => {
    if (typeof window === 'undefined') return
    
    const handleFullscreenChange = () => {
      setIsFullscreen(!!window.document.fullscreenElement)
    }

    window.document.addEventListener('fullscreenchange', handleFullscreenChange)
    return () => {
      window.document.removeEventListener('fullscreenchange', handleFullscreenChange)
    }
  }, [])

  // Handle window resize to ensure responsive sizing
  // This is especially important after document upload when container size may change
  useEffect(() => {
    if (typeof window === 'undefined' || typeof window.document === 'undefined') return

    const handleResize = () => {
      // Force react-pdf-viewer to recalculate layout by triggering a custom event
      // DO NOT dispatch 'resize' event here as it causes infinite loop
      const viewerContainer = window.document.querySelector('.pdf-viewer-container')
      if (viewerContainer && viewerContainer instanceof Element) {
        // Dispatch a custom event instead of 'resize' to avoid infinite loop
        const customEvent = new CustomEvent('pdf-viewer-resize', { bubbles: true })
        viewerContainer.dispatchEvent(customEvent)
      }
    }

    window.addEventListener('resize', handleResize)
    // Also listen for orientation changes on mobile
    window.addEventListener('orientationchange', handleResize)
    
    return () => {
      window.removeEventListener('resize', handleResize)
      window.removeEventListener('orientationchange', handleResize)
    }
  }, [])

  // Recalculate size when document changes (e.g., after upload)
  // CRITICAL: Use normalizedDocumentId instead of document?.id to prevent undefined access
  useEffect(() => {
    if (!normalizedDocumentId) return

    // Small delay to ensure DOM has updated and container has proper size
    const timeoutId = setTimeout(() => {
      // Force a resize event to trigger react-pdf-viewer recalculation
      window.dispatchEvent(new Event('resize'))
    }, 200)

    return () => clearTimeout(timeoutId)
  }, [normalizedDocumentId])

  // Note: PDF.js worker is configured via Worker component wrapper
  // No need to manually configure GlobalWorkerOptions

  // Handle creating a new highlight
  const handleCreateHighlight = useCallback(async (
    highlightAreas: HighlightArea[],
    selectedText: string,
    selectionData?: SelectionData
  ) => {
    // Use normalized values to ensure they're always defined
    if (!normalizedDocumentId || !normalizedUserId || !highlightAreas || highlightAreas.length === 0) return

    try {
      // Get the first highlight area (react-pdf-viewer provides multiple areas for multi-line selections)
      const firstArea = highlightAreas[0]
      
      // Convert pageIndex (0-based) to pageNumber (1-based)
      const pageNumber = firstArea.pageIndex + 1

      // Get current highlight color
      const color = safeAnnotationColors.find(c => c.id === currentHighlightColor) || safeAnnotationColors[0]
      const colorHex = (color as any)?.color || currentHighlightColorHex || '#ffeb3b'
      
      // Create highlight using highlight service
      const newHighlight = await highlightService.createHighlight({
        bookId: normalizedDocumentId,
        pageNumber,
        highlightedText: selectedText || '',
        colorId: currentHighlightColor,
        colorHex: colorHex,
        positionData: {
          highlightAreas,
          selectionData,
        },
      })

      // Add to local state and immediately update ref for instant display
      setHighlights(prev => {
        const updated = [...prev, newHighlight]
        // Immediately update ref so highlight appears without delay
        highlightsRef.current = updated
        return updated
      })
      
      // Mark document as having unsaved changes
      setHasUnsavedChanges(true)
      
      console.log('Highlight created:', newHighlight)
    } catch (error) {
      console.error('Error creating highlight:', error)
      alert('Failed to create highlight. Please try again.')
    }
  }, [
    // CRITICAL: Remove safeAnnotationColors from deps - access via closure instead
    // Arrays in dependency arrays cause comparison issues in React's 'co' function
    normalizedDocumentId, 
    normalizedUserId, 
    currentHighlightColor, 
    currentHighlightColorHex,
    // Use safeAnnotationColorsLength instead of the array itself
    safeAnnotationColorsLength
  ])

  // CRITICAL: highlightPlugin() uses React hooks internally, so it MUST be called unconditionally at the top level
  // DO NOT wrap it in useMemo - calling hooks inside useMemo violates React's Rules of Hooks
  // The plugin will handle its own reactivity internally
  // CRITICAL: Ensure handleCreateHighlight is defined before using it
  // Safety check: ensure all required dependencies are defined
  if (!handleCreateHighlight) {
    console.error('PDFViewerV2: handleCreateHighlight is undefined, cannot create highlight plugin')
  }
  // CRITICAL: Call highlightPlugin() directly at the top level, not inside useMemo
  // This ensures React's Rules of Hooks are not violated
  const highlightPluginInstance = highlightPlugin({
    renderHighlightTarget: (props: RenderHighlightTargetProps) => {
      if (!selectionEnabled) {
        return null
      }
      // Auto-open the highlight content popover at the selection location
      // so actions appear automatically after selection (without extra click).
      setTimeout(() => {
        try {
          props.toggle()
        } catch (_) {
          // no-op
        }
      }, 0)
      return null
    },
    renderHighlightContent: (props: RenderHighlightContentProps) => {
      // Render content for editing highlights
      // Safety check: ensure annotationColors is defined and is an array
      const colors = safeAnnotationColors
      const color = colors.find(c => c.id === currentHighlightColor) || colors[0]
      const colorHex = (color as any)?.color || currentHighlightColorHex || '#ffeb3b'
      
      // Safety check: ensure selectionRegion exists
      if (!props.selectionRegion) {
        return null
      }
      
      // Find if the selected text matches an existing highlight (for delete option)
      const existingHighlight = Array.isArray(highlightsRef.current) 
        ? highlightsRef.current.find(h => {
            const pageNumber = (props.highlightAreas?.[0]?.pageIndex ?? 0) + 1
            // Check if text matches and page matches
            const textMatches = h.highlighted_text && props.selectedText 
              ? h.highlighted_text.trim().toLowerCase() === props.selectedText.trim().toLowerCase()
              : false
            const pageMatches = h.page_number === pageNumber
            return textMatches && pageMatches
          })
        : null
      
      // Calculate responsive popup size based on viewport
      // Get viewport dimensions for responsive sizing
      const viewportWidth = typeof window !== 'undefined' ? window.innerWidth : 1200
      const viewportHeight = typeof window !== 'undefined' ? window.innerHeight : 800
      
      // Calculate responsive popup dimensions (smaller on mobile, larger on desktop)
      // Base sizes: mobile (viewport < 768px), tablet (768-1024px), desktop (>1024px)
      const isMobile = viewportWidth < 768
      const isTablet = viewportWidth >= 768 && viewportWidth < 1024
      
      const popupWidth = isMobile ? Math.min(280, viewportWidth * 0.85) 
        : isTablet ? Math.min(300, viewportWidth * 0.4)
        : Math.min(340, viewportWidth * 0.28)
      
      const popupWidthPercent = (popupWidth / viewportWidth) * 100
      const popupHeightPx = isMobile ? 200 : isTablet ? 220 : 240
      const popupHeightPercent = (popupHeightPx / viewportHeight) * 100
      
      // Calculate position with viewport boundary detection and spacing
      const leftPercent = props.selectionRegion.left || 0
      const topPercent = props.selectionRegion.top || 0
      const heightPercent = props.selectionRegion.height || 0
      
      // Add spacing from selection (responsive: ~1.5% on mobile, ~2.5% on desktop)
      const spacingOffset = isMobile ? 1.5 : 2.5
      const popupTopPercent = topPercent + heightPercent + spacingOffset
      
      // Check if popup would go off bottom of viewport
      const shouldPositionAbove = popupTopPercent + popupHeightPercent > 95
      
      // Final top position - either below (with spacing) or above selection
      const finalTopPercent = shouldPositionAbove 
        ? Math.max(2, topPercent - popupHeightPercent - spacingOffset)
        : popupTopPercent
      
      // Adjust horizontal position if popup would go off edges
      let adjustedLeft = leftPercent
      if (leftPercent + popupWidthPercent > 95) {
        // Shift left to keep it in viewport
        adjustedLeft = Math.max(2, leftPercent - (popupWidthPercent - (100 - leftPercent)))
      } else if (leftPercent < 2) {
        // Shift right if too close to left edge
        adjustedLeft = 2
      }
      
      return (
        <div
          style={{
            background: 'var(--color-surface, #111827)',
            border: '1px solid var(--color-border, #374151)',
            borderRadius: isMobile ? '10px' : '12px',
            padding: isMobile ? '12px' : '14px',
            position: 'absolute',
            left: `${adjustedLeft}%`,
            top: `${finalTopPercent}%`,
            zIndex: 1000,
            boxShadow: '0 8px 24px rgba(0, 0, 0, 0.3), 0 4px 8px rgba(0, 0, 0, 0.2)',
            width: `${popupWidthPercent}%`,
            maxWidth: `${popupWidth}px`,
            minWidth: isMobile ? '240px' : '260px',
            color: 'var(--color-text-primary, #f9fafb)',
            marginTop: shouldPositionAbove ? '0' : '8px',
            marginBottom: shouldPositionAbove ? '8px' : '0',
            animation: 'fadeIn 0.2s ease-out',
            transform: 'translateZ(0)',
          }}
        >
          {/* Visual connection indicator (arrow) - positioned outside border */}
          {!shouldPositionAbove && (
            <>
              <div
                style={{
                  position: 'absolute',
                  top: '-9px',
                  left: '20px',
                  width: 0,
                  height: 0,
                  borderLeft: '9px solid transparent',
                  borderRight: '9px solid transparent',
                  borderBottom: '9px solid var(--color-border, #374151)',
                  zIndex: 1001,
                }}
              />
              <div
                style={{
                  position: 'absolute',
                  top: '-8px',
                  left: '21px',
                  width: 0,
                  height: 0,
                  borderLeft: '8px solid transparent',
                  borderRight: '8px solid transparent',
                  borderBottom: '8px solid var(--color-surface, #111827)',
                  zIndex: 1002,
                }}
              />
            </>
          )}
          {shouldPositionAbove && (
            <>
              <div
                style={{
                  position: 'absolute',
                  bottom: '-9px',
                  left: '20px',
                  width: 0,
                  height: 0,
                  borderLeft: '9px solid transparent',
                  borderRight: '9px solid transparent',
                  borderTop: '9px solid var(--color-border, #374151)',
                  zIndex: 1001,
                }}
              />
              <div
                style={{
                  position: 'absolute',
                  bottom: '-8px',
                  left: '21px',
                  width: 0,
                  height: 0,
                  borderLeft: '8px solid transparent',
                  borderRight: '8px solid transparent',
                  borderTop: '8px solid var(--color-surface, #111827)',
                  zIndex: 1002,
                }}
              />
            </>
          )}

          {/* Highlight Color Indicator */}
          <div style={{
            display: 'flex',
            alignItems: 'center',
            gap: '8px',
            marginBottom: isMobile ? '8px' : '10px',
            padding: isMobile ? '6px 8px' : '8px 10px',
            borderRadius: '6px',
            backgroundColor: 'var(--color-background, #0f172a)',
            border: '1px solid var(--color-border, #374151)',
          }}>
            <div
              style={{
                width: isMobile ? '16px' : '18px',
                height: isMobile ? '16px' : '18px',
                backgroundColor: colorHex,
                border: '2px solid rgba(255, 255, 255, 0.3)',
                borderRadius: '4px',
                flexShrink: 0,
                boxShadow: '0 2px 4px rgba(0, 0, 0, 0.2)',
              }}
            />
            <span style={{
              fontSize: isMobile ? '11px' : '12px',
              color: 'var(--color-text-secondary, #d1d5db)',
              fontWeight: '500',
            }}>
              {color?.name || 'Highlight Color'}
            </span>
          </div>

          {/* Selected text preview - with scrolling */}
          <div style={{ 
            marginBottom: isMobile ? '10px' : '12px', 
            fontSize: isMobile ? '12px' : '13px', 
            color: 'var(--color-text-secondary, #d1d5db)',
            lineHeight: '1.5',
            padding: isMobile ? '8px 10px' : '10px 12px',
            borderRadius: '6px',
            backgroundColor: 'var(--color-background, #0f172a)',
            maxHeight: isMobile ? '80px' : '100px',
            overflowY: 'auto',
            overflowX: 'hidden',
            border: '1px solid var(--color-border, #374151)',
            wordWrap: 'break-word',
          }}>
            "{props.selectedText || ''}"
          </div>

          {/* Primary Action - Save Highlight */}
          <button
            style={{
              backgroundColor: colorHex,
              color: '#000',
              border: 'none',
              borderRadius: isMobile ? '6px' : '8px',
              padding: isMobile ? '8px 14px' : '10px 18px',
              cursor: 'pointer',
              fontSize: isMobile ? '13px' : '14px',
              fontWeight: '600',
              width: '100%',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              gap: isMobile ? '6px' : '8px',
              marginBottom: isMobile ? '8px' : '10px',
              transition: 'all 0.2s ease',
              boxShadow: '0 2px 4px rgba(0, 0, 0, 0.1)',
            }}
            onMouseEnter={(e) => {
              e.currentTarget.style.opacity = '0.9'
              e.currentTarget.style.transform = 'translateY(-1px)'
              e.currentTarget.style.boxShadow = '0 4px 8px rgba(0, 0, 0, 0.15)'
            }}
            onMouseLeave={(e) => {
              e.currentTarget.style.opacity = '1'
              e.currentTarget.style.transform = 'translateY(0)'
              e.currentTarget.style.boxShadow = '0 2px 4px rgba(0, 0, 0, 0.1)'
            }}
            onClick={async () => {
              if (props.selectedText && props.highlightAreas) {
                await handleCreateHighlight(props.highlightAreas, props.selectedText, props.selectionData)
              }
              props.cancel()
            }}
          >
            {/* Color square indicator */}
            <div
              style={{
                width: isMobile ? '14px' : '16px',
                height: isMobile ? '14px' : '16px',
                backgroundColor: colorHex,
                border: '2px solid rgba(0, 0, 0, 0.2)',
                borderRadius: '3px',
                flexShrink: 0,
              }}
            />
            <Save className={isMobile ? "w-3.5 h-3.5" : "w-4 h-4"} />
            Save Highlight
          </button>

          {/* Secondary Actions - Grouped */}
          <div style={{
            display: 'grid',
            gridTemplateColumns: '1fr 1fr',
            gap: isMobile ? '6px' : '8px',
            marginBottom: isMobile ? '8px' : '10px'
          }}>
            <button
              style={{
                backgroundColor: 'var(--color-surface-hover, #1f2937)',
                border: '1px solid var(--color-border, #374151)',
                borderRadius: '6px',
                padding: '6px 10px',
                cursor: 'pointer',
                fontSize: '12px',
                color: 'var(--color-text-primary, #f9fafb)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                gap: '4px',
                transition: 'background-color 0.2s',
              }}
              onMouseEnter={(e) => e.currentTarget.style.backgroundColor = 'var(--color-surface, #111827)'}
              onMouseLeave={(e) => e.currentTarget.style.backgroundColor = 'var(--color-surface-hover, #1f2937)'}
              onClick={() => {
                if (props.selectedText) {
                  setSelectedTextContext({
                    selectedText: props.selectedText,
                    beforeContext: '',
                    afterContext: '',
                    pageNumber: (props.highlightAreas?.[0]?.pageIndex ?? 0) + 1,
                    fullContext: props.selectedText
                  })
                  setChatMode('clarification')
                  if (!isChatOpen) toggleChat()
                }
                props.cancel()
              }}
            >
              <MessageSquare className="w-3.5 h-3.5" />
              Ask AI
            </button>
            <button
              style={{
                backgroundColor: 'var(--color-surface-hover, #1f2937)',
                border: '1px solid var(--color-border, #374151)',
                borderRadius: '6px',
                padding: '6px 10px',
                cursor: 'pointer',
                fontSize: '12px',
                color: 'var(--color-text-primary, #f9fafb)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                gap: '4px',
                transition: 'background-color 0.2s',
              }}
              onMouseEnter={(e) => e.currentTarget.style.backgroundColor = 'var(--color-surface, #111827)'}
              onMouseLeave={(e) => e.currentTarget.style.backgroundColor = 'var(--color-surface-hover, #1f2937)'}
              onClick={() => {
                if (props.selectedText) {
                  setSelectedTextContext({
                    selectedText: props.selectedText,
                    beforeContext: '',
                    afterContext: '',
                    pageNumber: (props.highlightAreas?.[0]?.pageIndex ?? 0) + 1,
                    fullContext: props.selectedText
                  })
                  setChatMode('further-reading')
                  if (!isChatOpen) toggleChat()
                }
                props.cancel()
              }}
            >
              <Lightbulb className="w-3.5 h-3.5" />
              Suggestions
            </button>
          </div>

          {/* Tertiary Actions */}
          <div style={{
            display: 'flex',
            gap: '8px'
          }}>
            {isEditorialMode ? (
              <button
                style={{
                  backgroundColor: 'var(--color-surface-hover, #1f2937)',
                  border: '1px solid var(--color-border, #374151)',
                  borderRadius: '6px',
                  padding: '6px 10px',
                  cursor: 'pointer',
                  fontSize: '12px',
                  color: 'var(--color-text-primary, #f9fafb)',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  gap: '4px',
                  flex: 1,
                  transition: 'background-color 0.2s',
                }}
                onMouseEnter={(e) => e.currentTarget.style.backgroundColor = 'var(--color-surface, #111827)'}
                onMouseLeave={(e) => e.currentTarget.style.backgroundColor = 'var(--color-surface-hover, #1f2937)'}
                onClick={() => {
                  if (props.selectedText) {
                    const pageNumber = (props.highlightAreas?.[0]?.pageIndex ?? 0) + 1
                    const citation = `> "${props.selectedText}" (Page ${pageNumber})`
                    addReviewCitation(citation)
                  }
                  props.cancel()
                }}
              >
                <PenTool className="w-3.5 h-3.5" />
                Review
              </button>
            ) : (
            <button
              style={{
                backgroundColor: 'var(--color-surface-hover, #1f2937)',
                border: '1px solid var(--color-border, #374151)',
                borderRadius: '6px',
                padding: '6px 10px',
                cursor: 'pointer',
                fontSize: '12px',
                color: 'var(--color-text-primary, #f9fafb)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                gap: '4px',
                flex: 1,
                transition: 'background-color 0.2s',
              }}
              onMouseEnter={(e) => e.currentTarget.style.backgroundColor = 'var(--color-surface, #111827)'}
              onMouseLeave={(e) => e.currentTarget.style.backgroundColor = 'var(--color-surface-hover, #1f2937)'}
              onClick={async () => {
                try {
                  if (document.id && userId && props.selectedText) {
                    await notesService.createNote(
                      userId,
                      document.id,
                      ((props.highlightAreas?.[0]?.pageIndex ?? 0) + 1),
                      props.selectedText,
                      'freeform',
                      undefined,
                      false
                    )
                    setHasUnsavedChanges(true)
                    setIsRightSidebarOpen(true)
                    setRightSidebarTab('notes')
                  }
                } catch (err) {
                  console.error('Failed to save note from selection popover', err)
                }
                props.cancel()
              }}
            >
              <StickyNote className="w-3.5 h-3.5" />
              Save Note
            </button>
            )}
            {/* Delete Highlight button - only show if selection matches existing highlight */}
            {existingHighlight && (
              <button
                style={{
                  backgroundColor: 'transparent',
                  border: '1px solid #ef4444',
                  borderRadius: '6px',
                  padding: '6px 10px',
                  cursor: 'pointer',
                  fontSize: '12px',
                  color: '#ef4444',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  gap: '4px',
                  transition: 'all 0.2s',
                }}
                onMouseEnter={(e) => {
                  e.currentTarget.style.backgroundColor = 'rgba(239, 68, 68, 0.1)'
                  e.currentTarget.style.color = '#dc2626'
                }}
                onMouseLeave={(e) => {
                  e.currentTarget.style.backgroundColor = 'transparent'
                  e.currentTarget.style.color = '#ef4444'
                }}
                onClick={async () => {
                  if (existingHighlight && window.confirm('Delete this highlight?')) {
                    try {
                      await highlightService.deleteHighlight(existingHighlight.id)
                      setHighlights(prev => prev.filter(h => h.id !== existingHighlight.id))
                      setHasUnsavedChanges(true)
                    } catch (error) {
                      console.error('Error deleting highlight:', error)
                      alert('Failed to delete highlight. Please try again.')
                    }
                  }
                  props.cancel()
                }}
              >
                <Trash2 className="w-3.5 h-3.5" />
                Delete
              </button>
            )}
            <button
              style={{
                backgroundColor: 'transparent',
                border: '1px solid var(--color-border, #374151)',
                borderRadius: '6px',
                padding: '6px 10px',
                cursor: 'pointer',
                fontSize: '12px',
                color: 'var(--color-text-secondary, #d1d5db)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                transition: 'background-color 0.2s',
              }}
              onMouseEnter={(e) => e.currentTarget.style.backgroundColor = 'var(--color-surface-hover, #1f2937)'}
              onMouseLeave={(e) => e.currentTarget.style.backgroundColor = 'transparent'}
              onClick={props.cancel}
            >
              <X className="w-3.5 h-3.5" />
            </button>
          </div>
        </div>
      )
    },
    renderHighlights: (props: RenderHighlightsProps) => {
      // #region agent log
      (() => {
        try {
          const isDev = !!(import.meta as any)?.env?.DEV;
          if (!isDev) return;
          fetch('/api/debug/log', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              location: 'PDFViewerV2.tsx:1686',
              message: 'renderHighlights entry',
              data: {
                pageIndex: props.pageIndex,
                highlightsCount: Array.isArray(highlightsRef.current) ? highlightsRef.current.length : 0,
              },
              timestamp: Date.now(),
              sessionId: 'debug-session',
              runId: 'run1',
              hypothesisId: 'C',
            }),
          }).catch(() => {});
        } catch {
          // swallow
        }
      })();
      // #endregion
      // Render existing highlights - use ref to avoid plugin recreation on highlight changes
      // Safety check: ensure highlightsRef.current is defined and is an array
      const highlights = Array.isArray(highlightsRef.current) ? highlightsRef.current : []
      const pageHighlights = highlights.filter((highlight) => highlight.page_number - 1 === props.pageIndex)
      
      if (pageHighlights.length === 0) {
        return null
      }
      
      return (
        <div>
          {pageHighlights.map((highlight) => {
            // Convert highlight position data to HighlightArea format
            const highlightAreas = highlight.position_data?.highlightAreas || []
            
            return highlightAreas
              .filter((area) => area.pageIndex === props.pageIndex)
              .map((area, idx) => {
                // #region agent log
                const cssProps = props.getCssProperties(area, props.rotation);
                (() => {
                  try {
                    const isDev = !!(import.meta as any)?.env?.DEV;
                    if (!isDev) return;
                    fetch('/api/debug/log', {
                      method: 'POST',
                      headers: { 'Content-Type': 'application/json' },
                      body: JSON.stringify({
                        location: 'PDFViewerV2.tsx:1704',
                        message: 'Highlight area CSS properties',
                        data: {
                          highlightId: highlight.id,
                          areaIndex: idx,
                          left: cssProps.left,
                          top: cssProps.top,
                          width: cssProps.width,
                          height: cssProps.height,
                          position: cssProps.position,
                          hasOverflow: (cssProps as any).overflow !== undefined,
                        },
                        timestamp: Date.now(),
                        sessionId: 'debug-session',
                        runId: 'run1',
                        hypothesisId: 'C',
                      }),
                    }).catch(() => {});
                  } catch {
                    // swallow
                  }
                })();
                // #endregion
                return (
                <div
                  key={`${highlight.id}-${idx}`}
                  data-highlight-id={highlight.id}
                  data-saved-highlight="true"
                  ref={(el) => {
                    // #region agent log
                    if (el) {
                      const computed = window.getComputedStyle(el);
                      const textLayer = el.closest('.rpv-core__text-layer');
                      const textLayerComputed = textLayer ? window.getComputedStyle(textLayer as Element) : null;
                      (() => {
                        try {
                          const isDev = !!(import.meta as any)?.env?.DEV;
                          if (!isDev) return;
                          fetch('/api/debug/log', {
                            method: 'POST',
                            headers: { 'Content-Type': 'application/json' },
                            body: JSON.stringify({
                              location: 'PDFViewerV2.tsx:1715',
                              message: 'Highlight element computed styles',
                              data: {
                                overflow: computed.overflow,
                                overflowX: computed.overflowX,
                                overflowY: computed.overflowY,
                                width: computed.width,
                                maxWidth: computed.maxWidth,
                                textLayerOverflow: textLayerComputed?.overflow,
                                textLayerOverflowX: textLayerComputed?.overflowX,
                                textLayerMaxWidth: textLayerComputed?.maxWidth,
                              },
                              timestamp: Date.now(),
                              sessionId: 'debug-session',
                              runId: 'run1',
                              hypothesisId: 'A,B,D',
                            }),
                          }).catch(() => {});
                        } catch {
                          // swallow
                        }
                      })();
                    }
                    // #endregion
                  }}
                  style={{
                    background: highlight.color_hex || '#ffeb3b',
                    opacity: 0.4,
                    cursor: 'pointer',
                    ...cssProps,
                  }}
                  onClick={() => {
                    // Handle highlight click (e.g., show notes, edit, etc.)
                    console.log('Highlight clicked:', highlight)
                    // TODO: Open highlight management panel or show highlight details
                  }}
                  onMouseEnter={(e) => {
                    // Show highlight on hover
                    e.currentTarget.style.opacity = '0.6'
                  }}
                  onMouseLeave={(e) => {
                    // Reset opacity on mouse leave
                    e.currentTarget.style.opacity = '0.4'
                  }}
                />
              )})
          })}
        </div>
      )
    },
  })

  // Create scroll mode plugin (do NOT wrap in useMemo; keep hook order consistent)
  const scrollModePluginInstance = scrollModePlugin()

  // Create zoom plugin (do NOT wrap in useMemo)
  const zoomPluginInstance = zoomPlugin({ enableShortcuts: false }) // Disable shortcuts, we'll handle them ourselves

  // Create rotate plugin (do NOT wrap in useMemo)
  const rotatePluginInstance = rotatePlugin()

  // Create search plugin (do NOT wrap in useMemo)
  // TEMPORARILY DISABLED: searchPlugin causing "t.get is not a function" error
  // const searchPluginInstance = searchPlugin()

  // Create page navigation plugin (do NOT wrap in useMemo)
  const pageNavigationPluginInstance = pageNavigationPlugin({ enableShortcuts: false }) // Disable shortcuts, we'll handle them ourselves

  // CRITICAL: Use useMemo with a guaranteed array dependency to prevent React's 'co' function from receiving undefined
  // All plugin instances are normalized to ensure they're never undefined in the dependency array
  // CRITICAL: Create stable primitive identifiers for plugins to use in dependency array
  // This prevents React from comparing undefined plugin instances
  // CRITICAL: Always use a non-empty default to prevent dependency array size changes
  // CRITICAL: Normalize plugin instances FIRST to ensure they're never undefined (use null as placeholder)
  // CRITICAL: This ensures the dependency array always has exactly 5 items, never changing size
  // CRITICAL: Extract values BEFORE useMemo to ensure they're always defined
  const safeHighlightPlugin = highlightPluginInstance ?? null
  const safeScrollModePlugin = scrollModePluginInstance ?? null
  const safeZoomPlugin = zoomPluginInstance ?? null
  const safeRotatePlugin = rotatePluginInstance ?? null
  const safePageNavPlugin = pageNavigationPluginInstance ?? null
  
  // CRITICAL: Create a stable array structure that ALWAYS has exactly 5 items
  // CRITICAL: This array is created outside useMemo to ensure it's always defined
  // CRITICAL: The array structure never changes - only the values inside change
  const pluginDependenciesArray = [
    safeHighlightPlugin,
    safeScrollModePlugin,
    safeZoomPlugin,
    safeRotatePlugin,
    safePageNavPlugin,
  ]
  
  // CRITICAL: Memoize plugin string IDs to ensure they're always defined and stable
  // CRITICAL: This ensures the dependency array always has exactly 5 items, never changing size
  // CRITICAL: Use individual normalized values directly in dependency array (not array indexing)
  // This ensures React always sees exactly 5 items, even on first render
  const pluginIds = useMemo(() => {
    // CRITICAL: Always return exactly 5 strings - never change the structure
    return {
      highlight: safeHighlightPlugin ? 'highlight' : 'no-highlight',
      scrollMode: safeScrollModePlugin ? 'scroll' : 'no-scroll',
      zoom: safeZoomPlugin ? 'zoom' : 'no-zoom',
      rotate: safeRotatePlugin ? 'rotate' : 'no-rotate',
      pageNav: safePageNavPlugin ? 'pagenav' : 'no-pagenav',
    }
  }, [
    // CRITICAL: Use normalized plugin instances directly - always exactly 5 items
    // CRITICAL: These are always defined (null if undefined) due to ?? null normalization above
    // This ensures the dependency array size never changes, preventing React comparison errors
    safeHighlightPlugin,
    safeScrollModePlugin,
    safeZoomPlugin,
    safeRotatePlugin,
    safePageNavPlugin,
  ])
  
  // CRITICAL: Create a string hash directly from plugin string IDs to ensure stable dependency array
  const pluginsHash = useMemo(() => {
    // CRITICAL: Always create a stable hash string - never empty to prevent dependency array size changes
    // CRITICAL: Ensure pluginsHash is always a non-empty string, never undefined
    const hash = `${pluginIds.highlight}-${pluginIds.scrollMode}-${pluginIds.zoom}-${pluginIds.rotate}-${pluginIds.pageNav}`
    // Double-check: ensure hash is never empty or undefined
    return hash && hash.length > 0 ? hash : 'plugins-initializing'
  }, [
    // CRITICAL: Dependency array MUST always have exactly 1 item (the pluginIds object) - never change size
    // Use the memoized pluginIds object to ensure array size is always consistent
    pluginIds,
  ])
  
  const plugins = useMemo(() => {
    // Ensure all plugins are defined before creating array
    if (!highlightPluginInstance || !scrollModePluginInstance || !zoomPluginInstance || 
        !rotatePluginInstance || !pageNavigationPluginInstance) {
      console.warn('⚠️ PDFViewerV2: Some plugins are undefined', {
        highlightPluginInstance: !!highlightPluginInstance,
        scrollModePluginInstance: !!scrollModePluginInstance,
        zoomPluginInstance: !!zoomPluginInstance,
        rotatePluginInstance: !!rotatePluginInstance,
        pageNavigationPluginInstance: !!pageNavigationPluginInstance,
      })
      return [] // Return empty array if plugins aren't ready
    }
    
    return [
      highlightPluginInstance,
      scrollModePluginInstance,
      zoomPluginInstance,
      rotatePluginInstance,
      // searchPluginInstance, // TEMPORARILY DISABLED due to "t.get is not a function" error
      pageNavigationPluginInstance,
      inkPlugin,
    ]
  }, [
    // CRITICAL: Use string hash instead of plugin instances to prevent undefined comparison
    // React's 'co' function crashes when comparing undefined objects
    // CRITICAL: pluginsHash is always a non-empty string, preventing dependency array size changes
    pluginsHash,
  ])

  // Cache blob URL and Uint8Array to prevent memory leaks and infinite re-renders
  const blobUrlRef = useRef<string | null>(null)
  const uint8ArrayRef = useRef<Uint8Array | null>(null)
  const documentIdRef = useRef<string | null>(null)
  const documentUrlRef = useRef<string | Uint8Array | null>(null)
  
  // CRITICAL: Process document.pdfData immediately without useMemo
  // This avoids React's dependency comparison function which throws on first render
  // when the previous dependency array is undefined
  // CRITICAL: Use normalizedDocumentId instead of document.id to prevent undefined access
  const processDocumentUrl = (): string | Uint8Array => {
    // pdfData is guaranteed to exist at this point due to early return above
    if (!document?.pdfData) {
      throw new Error('No PDF data available - this should not happen')
    }

    // If it's already a string (URL), return it
    if (typeof document.pdfData === 'string') {
      return document.pdfData
    }

    // If it's a Blob, create a blob URL (cached)
    if (document.pdfData instanceof Blob) {
      // Only create new blob URL if document changed
      // CRITICAL: Use normalizedDocumentId instead of document.id
      if (documentIdRef.current !== normalizedDocumentId || !blobUrlRef.current) {
        // Clean up old blob URL if document changed
        if (blobUrlRef.current) {
          URL.revokeObjectURL(blobUrlRef.current)
        }
        blobUrlRef.current = URL.createObjectURL(document.pdfData)
        documentIdRef.current = normalizedDocumentId
      }
      return blobUrlRef.current
    }

    // If it's an ArrayBuffer, cache the Uint8Array to prevent infinite re-renders
    if (document.pdfData instanceof ArrayBuffer) {
      // Only recreate if document changed or ref is empty
      // CRITICAL: Use normalizedDocumentId instead of document.id
      if (documentIdRef.current !== normalizedDocumentId || !uint8ArrayRef.current) {
        try {
          // Always clone the ArrayBuffer to prevent detachment
          const clonedBuffer = document.pdfData.slice(0)
          uint8ArrayRef.current = new Uint8Array(clonedBuffer)
          documentIdRef.current = normalizedDocumentId
          console.log('✅ PDFViewerV2: Cloned ArrayBuffer for PDF.js:', {
            originalSize: document.pdfData.byteLength,
            clonedSize: clonedBuffer.byteLength,
            documentId: normalizedDocumentId
          });
        } catch (error) {
          // If cloning fails, the ArrayBuffer is likely already detached or corrupted
          console.error('❌ PDFViewerV2: Failed to clone ArrayBuffer:', error)
          throw new Error('PDF data is corrupted or detached. Please try re-opening the document.')
        }
      }
      return uint8ArrayRef.current
    }

    // Fallback: try to convert to Uint8Array (shouldn't reach here if pdfData is ArrayBuffer)
    try {
      // CRITICAL: Use normalizedDocumentId instead of document.id
      if (documentIdRef.current !== normalizedDocumentId || !uint8ArrayRef.current) {
        uint8ArrayRef.current = new Uint8Array(document.pdfData as ArrayBuffer)
        documentIdRef.current = normalizedDocumentId
      }
      return uint8ArrayRef.current
    } catch (error) {
      console.error('❌ PDFViewerV2: Failed to convert pdfData to Uint8Array:', error)
      throw new Error('PDF data format is invalid. Please try re-opening the document.')
    }
  }
  
  // Cleanup blob URL and refs when document changes or component unmounts
  // CRITICAL: Use normalized documentId in dependency array to prevent React comparison error
  // CRITICAL: normalizedDocumentId is always a string (never undefined) due to ?? '' fallback
  // CRITICAL: Ensure dependency array is always an array with a defined value
  const safeNormalizedDocumentId = normalizedDocumentId || ''
  useEffect(() => {
    return () => {
      if (blobUrlRef.current) {
        URL.revokeObjectURL(blobUrlRef.current)
        blobUrlRef.current = null
      }
      // Clear Uint8Array ref when document changes
      // CRITICAL: Use safeNormalizedDocumentId instead of document.id to prevent undefined access
      if (documentIdRef.current !== safeNormalizedDocumentId) {
        uint8ArrayRef.current = null
        documentIdRef.current = null
      }
    }
  }, [safeNormalizedDocumentId]) // safeNormalizedDocumentId is always a string, never undefined

  // Sync ref with state when currentParagraphIndex changes
  // CRITICAL: Normalize currentParagraphIndex to prevent undefined in dependency array
  const normalizedCurrentParagraphIndex = useMemo(() => {
    return currentParagraphIndex !== null && currentParagraphIndex !== undefined ? currentParagraphIndex : null
  }, [currentParagraphIndex])
  
  useEffect(() => {
    currentParagraphIndexRef.current = normalizedCurrentParagraphIndex
  }, [normalizedCurrentParagraphIndex])

  // Memoized handler for paragraph index updates to prevent infinite loops
  const handleParagraphMouseEnter = useCallback((paragraphIdx: number | undefined) => {
    // CRITICAL: Prevent any updates if already updating or during render
    if (isUpdatingParagraphRef.current || paragraphIdx === undefined) {
      return
    }
    
    // Only update if value actually changed
    if (currentParagraphIndexRef.current !== paragraphIdx) {
      // Set flag immediately to prevent any concurrent updates
      isUpdatingParagraphRef.current = true
      currentParagraphIndexRef.current = paragraphIdx
      
      // Use setTimeout to defer state update to next event loop
      // This ensures we're not in a render cycle
      setTimeout(() => {
        if (currentParagraphIndexRef.current === paragraphIdx) {
          setCurrentParagraphIndex(paragraphIdx)
        }
        // Reset flag after a delay to prevent rapid updates
        setTimeout(() => {
          isUpdatingParagraphRef.current = false
        }, 100)
      }, 0)
    }
  }, [])

  // Handle document load
  const handleDocumentLoad = useCallback((e: DocumentLoadEvent) => {
    console.log('PDF loaded:', e.doc.numPages)
    setNumPages(e.doc.numPages)
    updatePDFViewer({ currentPage: 1, numPages: e.doc.numPages })
  }, [updatePDFViewer])

  // Handle page change
  const handlePageChange = useCallback((e: PageChangeEvent) => {
    updatePDFViewer({ currentPage: e.currentPage + 1 }) // Convert 0-based to 1-based
  }, [updatePDFViewer])

  // Handle zoom change
  const handleZoom = useCallback((e: ZoomEvent) => {
    updatePDFViewer({ zoom: e.scale })
  }, [updatePDFViewer])

  // Handle rotation change
  const handleRotate = useCallback((e: RotateEvent) => {
    updatePDFViewer({ rotation: e.rotation })
  }, [updatePDFViewer])
  
  // CRITICAL: Early returns MUST come AFTER all hooks are called
  // This ensures React's Rules of Hooks are followed - hooks must be called in the same order every render
  if (!document || !document.pdfData) {
    return (
      <div className="flex items-center justify-center h-full">
        <div className="text-center">
          <p className="text-lg mb-2" style={{ color: 'var(--color-text-secondary)' }}>
            No document loaded
          </p>
        </div>
      </div>
    )
  }
  
  if (!document.id) {
    return (
      <div className="flex items-center justify-center h-full">
        <div className="text-center">
          <p className="text-lg mb-2" style={{ color: 'var(--color-text-secondary)' }}>
            Loading document...
          </p>
        </div>
      </div>
    )
  }
  
  // CRITICAL: Process document URL AFTER early returns to ensure document exists
  // This prevents accessing undefined properties during render
  const documentUrl = processDocumentUrl()
  
  // Keyboard shortcuts
  useEffect(() => {
    const handleKeyPress = (e: KeyboardEvent) => {
      // Don't handle keyboard shortcuts when typing in input fields
      if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) {
        return
      }
      
      switch (e.key) {
        case 'ArrowLeft':
          if (normalizedCurrentPage > 1) {
            updatePDFViewer({ currentPage: normalizedCurrentPage - 1 })
            pageNavigationPluginInstance.jumpToPage(normalizedCurrentPage - 2) // Convert to 0-based
          }
          break
        case 'ArrowRight':
          if (normalizedNumPages > 0 && normalizedCurrentPage < normalizedNumPages) {
            updatePDFViewer({ currentPage: normalizedCurrentPage + 1 })
            pageNavigationPluginInstance.jumpToPage(normalizedCurrentPage) // Convert to 0-based
          }
          break
        case '+':
        case '=':
          if (!e.shiftKey) {
            e.preventDefault()
            const newZoom = Math.min(normalizedZoom + 0.1, 3)
            updatePDFViewer({ zoom: newZoom })
            zoomPluginInstance.zoomTo(newZoom)
          }
          break
        case '-':
        case '_':
          if (!e.shiftKey) {
            e.preventDefault()
            const newZoom = Math.max(normalizedZoom - 0.1, 0.5)
            updatePDFViewer({ zoom: newZoom })
            zoomPluginInstance.zoomTo(newZoom)
          }
          break
        case 'r':
        case 'R':
          if (!e.shiftKey && !e.ctrlKey && !e.metaKey) {
            e.preventDefault()
            // Programmatically rotate forward
            // @ts-ignore - rotate is provided by plugin instance
            rotatePluginInstance.rotate?.()
          }
          break
        case 'm':
        case 'M':
          if (!e.shiftKey && !e.ctrlKey && !e.metaKey) {
            e.preventDefault()
            toggleReadingMode()
          }
          break
        case 'j':
        case 'J':
          if (normalizedReadingMode && !e.shiftKey && !e.ctrlKey && !e.metaKey) {
            e.preventDefault()
            updateTypography({ textAlign: normalizedTextAlign === 'justify' ? 'left' : 'justify' })
          }
          break
        case 'f':
        case 'F':
          if (normalizedReadingMode && !e.shiftKey && !e.ctrlKey && !e.metaKey) {
            e.preventDefault()
            updateTypography({ focusMode: !normalizedFocusMode })
          }
          break
        case 'g':
        case 'G':
          if (normalizedReadingMode && !e.shiftKey && !e.ctrlKey && !e.metaKey) {
            e.preventDefault()
            updateTypography({ readingGuide: !normalizedReadingGuide })
          }
          break
        case 'Escape':
          if (contextMenu) {
            setContextMenu(null)
          } else if (normalizedReadingMode) {
            e.preventDefault()
            updatePDFViewer({ readingMode: false })
          }
          break
        default:
          break
      }
    }
    
    window.addEventListener('keydown', handleKeyPress)
    return () => {
      window.removeEventListener('keydown', handleKeyPress)
    }
  }, [
    // CRITICAL: Use normalized primitive values instead of nested object properties
    // This prevents React's comparison function from accessing .length on undefined
    normalizedCurrentPage,
    normalizedZoom,
    normalizedReadingMode,
    normalizedNumPages,
    normalizedTextAlign,
    normalizedFocusMode,
    normalizedReadingGuide,
    updatePDFViewer,
    updateTypography,
    toggleReadingMode,
    contextMenu ? true : false, // Normalize contextMenu to boolean
    pageNavigationPluginInstance,
    zoomPluginInstance,
    rotatePluginInstance,
  ])

  // Render reading mode
  const renderReadingMode = () => {
    // Safety check: ensure pageTexts exists
    // CRITICAL: Use normalized arrays instead of accessing document directly
    if (normalizedPageTexts.length === 0) {
      return (
        <div className="flex items-center justify-center h-full">
          <div className="text-center">
            <p className="text-lg mb-2" style={{ color: 'var(--color-text-secondary)' }}>
              Page text not available. Please wait for the document to finish loading.
            </p>
          </div>
        </div>
      )
    }

    // Get theme-based styles
    const getThemeStyles = () => {
      switch (typography.theme) {
        case 'reading':
          // Reading mode theme - optimized for monitor reading
          return {
            background: 'bg-[#faf8f3]', // Match header color exactly
            text: 'text-[#2c2416]',
            headerBg: 'bg-[#faf8f3]/90',
            headerBorder: 'border-[#d4c9b8]',
            buttonBg: 'bg-[#e5dfd2]',
            buttonHover: 'hover:bg-[#d4c9b8]',
            buttonText: 'text-[#2c2416]',
            indicatorBg: 'bg-[#8b7355]',
            highlightBg: 'bg-[#d4a574]/30',
            progressBg: 'bg-[#8b7355]'
          }
        case 'dark':
          return {
            background: 'bg-gradient-to-br from-gray-900 via-gray-800 to-gray-900',
            text: 'text-gray-100',
            headerBg: 'bg-gray-800/90',
            headerBorder: 'border-gray-700',
            buttonBg: 'bg-gray-700',
            buttonHover: 'hover:bg-gray-600',
            buttonText: 'text-gray-100',
            indicatorBg: 'bg-gray-700',
            highlightBg: 'bg-blue-900/50',
            progressBg: 'bg-blue-500'
          }
        case 'sepia':
          return {
            background: 'bg-gradient-to-br from-amber-50 via-yellow-50 to-amber-100',
            text: 'text-amber-900',
            headerBg: 'bg-amber-100/90',
            headerBorder: 'border-amber-300',
            buttonBg: 'bg-amber-200',
            buttonHover: 'hover:bg-amber-300',
            buttonText: 'text-amber-900',
            indicatorBg: 'bg-amber-600',
            highlightBg: 'bg-amber-300',
            progressBg: 'bg-amber-500'
          }
        default: // light
          return {
            background: 'bg-gradient-to-br from-amber-50 via-white to-orange-50',
            text: 'text-gray-800',
            headerBg: 'bg-white/90',
            headerBorder: 'border-amber-200',
            buttonBg: 'bg-amber-100',
            buttonHover: 'hover:bg-amber-200',
            buttonText: 'text-amber-900',
            indicatorBg: 'bg-amber-500',
            highlightBg: 'bg-amber-200',
            progressBg: 'bg-amber-500'
          }
      }
    }

    const getFontFamily = () => {
      switch (typography.fontFamily) {
        case 'serif':
          return 'font-serif'
        case 'mono':
          return 'font-mono'
        default:
          return 'font-sans'
      }
    }

    const themeStyles = getThemeStyles()
    const fontClass = getFontFamily()
    const pageNumber = pdfViewer.currentPage

    // Calculate progress percentage
    const progressPercentage = numPages ? (pageNumber / numPages) * 100 : 0

    // Render page content
    const renderPageContent = (pageNum: number) => {
      // Get page text
      // CRITICAL: Use normalized arrays instead of accessing document directly
      const rawPageText = normalizedPageTexts[pageNum - 1]
      
      // Sanitize page text
      let pageText: string
      if (rawPageText === null || rawPageText === undefined) {
        pageText = ''
      } else if (typeof rawPageText === 'string') {
        pageText = rawPageText
      } else if (typeof rawPageText === 'object') {
        try {
          pageText = JSON.stringify(rawPageText)
        } catch (e) {
          pageText = String(rawPageText)
        }
      } else {
        pageText = String(rawPageText)
      }
      
      if (!pageText) {
        return (
          <div className={`text-center py-8 ${themeStyles.text} opacity-50`}>
            No text available for page {pageNum}.
          </div>
        )
      }

      const segments = parseTextWithBreaks(pageText)
      // Safety check: ensure segments is an array
      if (!Array.isArray(segments)) {
        console.error('PDFViewerV2: parseTextWithBreaks returned non-array:', segments)
        return (
          <div className={`text-center py-8 ${themeStyles.text} opacity-50`}>
            Error processing page {pageNum} text.
          </div>
        )
      }
      const totalWords = segments.filter(s => s.type === 'word').length
      const wordsRead = tts.currentWordIndex !== null ? tts.currentWordIndex + 1 : 0
      
      // Calculate spacing
      const baseSpacing = {
        line: 0.5,
        paragraph: 1.0,
        section: 2.0
      }
      
      const spacing = {
        line: baseSpacing.line * typography.spacingMultiplier,
        paragraph: baseSpacing.paragraph * typography.spacingMultiplier,
        section: baseSpacing.section * typography.spacingMultiplier
      }
      
      return (
        <div>
          {/* Word count indicator */}
          <div className={`text-xs ${themeStyles.text} opacity-50 mb-4 text-center`}>
            {wordsRead} / {totalWords} words {wordsRead > 0 && `(${Math.round((wordsRead / totalWords) * 100)}%)`}
          </div>
          
          <div 
            className={`${themeStyles.text} ${fontClass}`}
            style={{
              fontSize: `${typography.fontSize}px`,
              lineHeight: typography.lineHeight,
              textAlign: typography.textAlign,
              hyphens: typography.textAlign === 'justify' ? 'auto' : 'none',
              userSelect: 'text',
              WebkitUserSelect: 'text',
              MozUserSelect: 'text',
              msUserSelect: 'text'
            }}
            data-page-number={pageNum}
          >
            {segments.map((segment, index) => {
              if (segment.type === 'break') {
                if (segment.breakLevel === 1) {
                  return <span key={`break-${index}`}> </span>
                } else if (segment.breakLevel === 2) {
                  return <div key={`break-${index}`} style={{ marginTop: `${spacing.line}em` }} />
                } else if (segment.breakLevel === 3) {
                  return <div key={`break-${index}`} style={{ marginTop: `${spacing.paragraph}em` }} />
                } else if (segment.breakLevel === 4) {
                  return (
                    <div key={`break-${index}`} style={{ marginTop: `${spacing.section}em`, marginBottom: `${spacing.section}em` }}>
                      <div className={`border-t ${themeStyles.text} opacity-20 my-4`} />
                    </div>
                  )
                }
              } else if (segment.type === 'table') {
                return (
                  <div key={`table-${index}`} className="my-4 overflow-x-auto">
                    <table className={`min-w-full border-collapse border ${themeStyles.text} opacity-90`}>
                      <tbody>
                        {segment.tableData?.map((row, rowIdx) => {
                          const rowText = typeof row === 'string' ? row : String(row || '')
                          const cells = rowText.split('\t')
                          return (
                            <tr key={rowIdx} className="border-b">
                              {cells.map((cell, cellIdx) => (
                                <td 
                                  key={cellIdx} 
                                  className="border px-3 py-2 text-sm"
                                  style={{ fontFamily: 'monospace' }}
                                >
                                  {cell.trim()}
                                </td>
                              ))}
                            </tr>
                          )
                        })}
                      </tbody>
                    </table>
                  </div>
                )
              } else if (segment.type === 'formula') {
                return (
                  <span
                    key={`formula-${index}`}
                    className={`inline-block px-2 py-1 mx-1 rounded ${themeStyles.text} bg-opacity-10`}
                    style={{
                      fontFamily: 'monospace',
                      fontSize: `${typography.fontSize * 0.95}px`,
                      backgroundColor: themeStyles.text.includes('gray-100') ? '#1f2937' : '#f3f4f6'
                    }}
                  >
                    {segment.content}
                  </span>
                )
              } else if (segment.type === 'word') {
                const isCurrentParagraph = segment.paragraphIndex === currentParagraphIndex
                const isTTSHighlighted = tts.highlightCurrentWord && 
                                     tts.currentWordIndex === segment.wordIndex && 
                                     pageNum === pageNumber
                
                // Check if this word is within a user highlight
                let userHighlight: HighlightType | undefined
                const pageHighlights = highlights.filter(h => h.page_number === pageNum && !h.is_orphaned)
                
                // Calculate approximate character position
                const cumulativeTextLength = segments.slice(0, index).reduce((sum, seg) => 
                  sum + (seg.type === 'word' ? seg.content.length + 1 : 0), 0
                )
                
                for (const hl of pageHighlights) {
                  if (hl.text_start_offset !== undefined && hl.text_end_offset !== undefined) {
                    if (cumulativeTextLength >= hl.text_start_offset && 
                        cumulativeTextLength < hl.text_end_offset) {
                      userHighlight = hl
                      break
                    }
                  }
                }
                
                // Apply focus mode dimming
                const opacity = typography.focusMode && !isCurrentParagraph ? 0.3 : 1
                
                // Apply reading guide
                const hasParagraphIndicator = typography.readingGuide && isCurrentParagraph
                
                return (
                  <span
                    key={`word-${index}`}
                    className={`inline-block transition-all duration-200 ${
                      isTTSHighlighted 
                        ? `${themeStyles.highlightBg} px-1 rounded shadow-sm transform scale-105` 
                        : 'bg-transparent'
                    }`}
                    style={{
                      opacity,
                      backgroundColor: userHighlight ? `${userHighlight.color_hex}40` : undefined,
                      borderLeft: hasParagraphIndicator && segment.wordIndex === segment.paragraphIndex ? '3px solid currentColor' : undefined,
                      paddingLeft: hasParagraphIndicator && segment.wordIndex === segment.paragraphIndex ? '0.5em' : undefined
                    }}
                    title={userHighlight ? `Highlight: ${userHighlight.highlighted_text}` : undefined}
                    // TEMPORARILY DISABLED: onMouseEnter handler causing infinite render loop
                    // TODO: Re-enable with proper debouncing/throttling
                    // onMouseEnter={(e: React.MouseEvent) => {
                    //   e.stopPropagation()
                    //   handleParagraphMouseEnter(segment.paragraphIndex)
                    // }}
                  >
                    {segment.content}
                  </span>
                )
              }
              return null
            })}
          </div>
        </div>
      )
    }

    // Render reading mode view
    return (
      <div className={`flex-1 flex flex-col h-full ${themeStyles.background}`} style={{ paddingBottom: '100px' }}>
        {/* Reading Mode Header */}
        <div className={`sticky top-0 z-50 ${themeStyles.headerBg} backdrop-blur-sm border-b ${themeStyles.headerBorder} shadow-sm`}>

          <div className="flex items-center justify-between p-4">
            <div className="flex items-center gap-4">
              <button
                onClick={toggleReadingMode}
                className={`flex items-center gap-2 px-4 py-2 ${themeStyles.buttonBg} ${themeStyles.buttonHover} ${themeStyles.buttonText} rounded-lg transition-colors font-medium shadow-sm`}
                title="Exit Reading Mode (Press M or Escape)"
              >
                <Eye className="w-4 h-4" />
                <span>Exit Reading Mode</span>
              </button>
              
              <div className={`flex items-center gap-2 text-sm ${themeStyles.text}`}>
                <BookOpen className="w-4 h-4" />
                <span>
                  {pdfViewer.scrollMode === 'single' 
                    ? `Page ${pageNumber} of ${numPages}` 
                    : `${numPages} pages total`}
                </span>
              </div>
            </div>

            <div className="flex items-center gap-2">
              {/* Scroll Mode Toggle */}
              <div className="flex items-center gap-1">
                <button
                  onClick={() => updatePDFViewer({ scrollMode: 'single' })}
                  className={`px-3 py-1.5 text-xs font-medium rounded-l-lg transition-colors ${
                    pdfViewer.scrollMode === 'single' 
                      ? `${themeStyles.buttonBg} ${themeStyles.buttonText}` 
                      : `${themeStyles.text} opacity-60 hover:opacity-80`
                  }`}
                  title="One Page Mode"
                >
                  One Page
                </button>
                <button
                  onClick={() => updatePDFViewer({ scrollMode: 'continuous' })}
                  className={`px-3 py-1.5 text-xs font-medium rounded-r-lg transition-colors ${
                    pdfViewer.scrollMode === 'continuous' 
                      ? `${themeStyles.buttonBg} ${themeStyles.buttonText}` 
                      : `${themeStyles.text} opacity-60 hover:opacity-80`
                  }`}
                  title="Scrolling Mode"
                >
                  Scrolling
                </button>
              </div>
              
              {/* Page Navigation - Only show in single page mode */}
              {pdfViewer.scrollMode === 'single' && (
                <>
                  <button
                    onClick={() => updatePDFViewer({ currentPage: Math.max(1, pageNumber - 1) })}
                    disabled={pageNumber <= 1}
                    className={`p-2 ${themeStyles.buttonBg} ${themeStyles.buttonHover} ${themeStyles.buttonText} rounded-lg disabled:opacity-50 disabled:cursor-not-allowed transition-colors`}
                  >
                    <ChevronLeft className="w-5 h-5" />
                  </button>
                  <button
                    onClick={() => updatePDFViewer({ currentPage: Math.min(numPages, pageNumber + 1) })}
                    disabled={!numPages || pageNumber >= numPages}
                    className={`p-2 ${themeStyles.buttonBg} ${themeStyles.buttonHover} ${themeStyles.buttonText} rounded-lg disabled:opacity-50 disabled:cursor-not-allowed transition-colors`}
                  >
                    <ChevronRight className="w-5 h-5" />
                  </button>
                </>
              )}
            </div>
          </div>
        </div>

        {/* Reading Mode Content */}
        <div className="flex-1 overflow-y-auto">
          {pdfViewer.scrollMode === 'continuous' ? (
            // Continuous scroll mode - render all pages
            <div className="mx-auto px-8 py-12" style={{ maxWidth: `${typography.maxWidth}px`, userSelect: 'text', WebkitUserSelect: 'text' }}>
              {numPages && Array.from({ length: numPages }, (_, i) => i + 1).map((pageNum) => (
                <div 
                  key={pageNum} 
                  className="mb-16 last:mb-0" 
                  data-page-number={pageNum}
                  style={{ userSelect: 'text', WebkitUserSelect: 'text' }}
                >
                  <div className={`text-sm ${themeStyles.text} opacity-50 mb-4 text-center`}>
                    — Page {pageNum} —
                  </div>
                  {renderPageContent(pageNum)}
                </div>
              ))}
            </div>
          ) : (
            // Single page mode - render current page only
            <div className="mx-auto px-8 py-12" style={{ maxWidth: `${typography.maxWidth}px`, userSelect: 'text', WebkitUserSelect: 'text' }}>
              {renderPageContent(pageNumber)}
            </div>
          )}
        </div>
      </div>
    )
  }

  // If reading mode is enabled, render reading mode instead of PDF viewer
  if (pdfViewer.readingMode) {
    return (
      <>
        {renderReadingMode()}
        {/* Context Menu */}
        {contextMenu && (
          <ContextMenu
            x={contextMenu.x}
            y={contextMenu.y}
            options={createAIContextMenuOptions(
              handleClarification,
              handleFurtherReading,
              handleSaveNote
            )}
            onClose={() => setContextMenu(null)}
          />
        )}
        {/* AudioWidget now rendered at ThemedApp level - visible in all modes */}
      </>
    )
  }

  // Render PDF viewer with custom toolbar
  return (
    <>
      <div
        // reader-v3 scopes the wave-A palette (src/styles/readerTheme.css).
        // Flag off => no class => the current appearance is untouched, so
        // rollback removes a class rather than reverting styles.
        className={FEATURES.readerV3 ? 'reader-v3' : undefined}
        style={{
          position: 'absolute',
          top: 0,
          left: 0,
          right: 0,
          bottom: 0,
          display: 'flex',
          flexDirection: 'column',
          width: '100%',
          height: '100%',
          minHeight: 0  // Allow flex child to shrink below content size
        }}
      >
        {/* Custom Toolbar */}
        <div
          className={`flex flex-wrap items-center justify-center gap-4 px-4 py-3 border-b transition-all duration-300${FEATURES.readerV3 ? ' rv-bar' : ''}`}
          style={{
            // rv-bar supplies its own warm background/border when readerV3 is
            // on; these remain the fallback for the current theme.
            backgroundColor: 'var(--color-surface)',
            borderColor: 'var(--color-border)',
            minHeight: isHeaderCollapsed ? '48px' : '60px',
            overflow: isHeaderCollapsed ? 'hidden' : 'visible',
            maxHeight: isHeaderCollapsed ? '48px' : 'none'
          }}
          onContextMenu={handleContextMenu}
        >
          {/* Collapse/Expand Button */}
          <button
            onClick={() => setIsHeaderCollapsed(!isHeaderCollapsed)}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
            style={{ 
              color: 'var(--color-text-primary)', 
              backgroundColor: 'transparent'
            }}
            title={isHeaderCollapsed ? 'Expand Header' : 'Collapse Header'}
            aria-label={isHeaderCollapsed ? 'Expand Header' : 'Collapse Header'}
          >
            {isHeaderCollapsed ? <ChevronDown className="w-5 h-5" /> : <ChevronUp className="w-5 h-5" />}
          </button>
          
          {!isHeaderCollapsed && (
            <>
          {/* Fullscreen */}
          <button
            onClick={toggleFullscreen}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
            style={{ 
              color: 'var(--color-text-primary)', 
              backgroundColor: isFullscreen ? 'var(--color-primary-light)' : 'transparent'
            }}
            title={isFullscreen ? 'Exit Fullscreen' : 'Enter Fullscreen'}
          >
            <Maximize2 className="w-5 h-5" />
          </button>
          
          {/* Separator */}
          <div className="w-px h-6" style={{ backgroundColor: 'var(--color-border)' }} />
          
          {/* Page Navigation */}
          <div className="flex items-center gap-2">
            <button
              onClick={() => {
                pageNavigationPluginInstance.jumpToPage(0)
                updatePDFViewer({ currentPage: 1 })
              }}
              disabled={pdfViewer.currentPage <= 1}
              className="p-2 rounded-lg disabled:opacity-50 disabled:cursor-not-allowed transition-colors w-9 h-9 flex items-center justify-center"
              style={{ color: 'var(--color-text-primary)', backgroundColor: 'transparent' }}
              title="First Page"
            >
              <ChevronsLeft className="w-5 h-5" />
            </button>
            <button
              onClick={() => {
                pageNavigationPluginInstance.jumpToPreviousPage()
              }}
              disabled={pdfViewer.currentPage <= 1}
              className="p-2 rounded-lg disabled:opacity-50 disabled:cursor-not-allowed transition-colors w-9 h-9 flex items-center justify-center"
              style={{ color: 'var(--color-text-primary)', backgroundColor: 'transparent' }}
              title="Previous Page"
            >
              <ChevronLeft className="w-5 h-5" />
            </button>
            
            {/* Current Page Display */}
            <div className="flex items-center gap-2">
              <input
                type="number"
                min="1"
                max={numPages || 1}
                value={pdfViewer.currentPage}
                onChange={(e) => {
                  const page = parseInt(e.target.value, 10)
                  if (page >= 1 && page <= (numPages || 1)) {
                    updatePDFViewer({ currentPage: page })
                    pageNavigationPluginInstance.jumpToPage(page - 1) // Convert to 0-based
                  }
                }}
                className="w-12 sm:w-16 px-2 py-1 text-center text-sm rounded border"
                style={{
                  color: 'var(--color-text-primary)',
                  backgroundColor: 'var(--color-surface)',
                  borderColor: 'var(--color-border)'
                }}
                title="Page number"
              />
              <span className="text-sm" style={{ color: 'var(--color-text-secondary)' }}>
                of {numPages || 0}
              </span>
            </div>

            {/* Reading position. The bare "of N" above answers "where does this
                end"; the ring answers "how far in am I" without the user doing
                the division. Additive — the existing controls are unchanged. */}
            {FEATURES.readerV3 && (
              <ReadingProgressRing
                currentPage={pdfViewer.currentPage}
                totalPages={numPages || null}
                annotationCount={safeHighlights.length}
              />
            )}
            
            <button
              onClick={() => {
                pageNavigationPluginInstance.jumpToNextPage()
              }}
              disabled={!numPages || pdfViewer.currentPage >= numPages}
              className="p-2 rounded-lg disabled:opacity-50 disabled:cursor-not-allowed transition-colors w-9 h-9 flex items-center justify-center"
              style={{ color: 'var(--color-text-primary)', backgroundColor: 'transparent' }}
              title="Next Page"
            >
              <ChevronRight className="w-5 h-5" />
            </button>
            <button
              onClick={() => {
                if (numPages) {
                  pageNavigationPluginInstance.jumpToPage(numPages - 1)
                  updatePDFViewer({ currentPage: numPages })
                }
              }}
              disabled={!numPages || pdfViewer.currentPage >= numPages}
              className="p-2 rounded-lg disabled:opacity-50 disabled:cursor-not-allowed transition-colors w-9 h-9 flex items-center justify-center"
              style={{ color: 'var(--color-text-primary)', backgroundColor: 'transparent' }}
              title="Last Page"
            >
              <ChevronsRight className="w-5 h-5" />
            </button>
          </div>
          
          {/* Separator */}
          <div className="w-px h-6" style={{ backgroundColor: 'var(--color-border)' }} />
          
          {/* Zoom Controls */}
          <div className="flex items-center gap-2">
            <button
              onClick={() => {
                const newZoom = Math.max(pdfViewer.zoom - 0.1, 0.5)
                updatePDFViewer({ zoom: newZoom })
                zoomPluginInstance.zoomTo(newZoom)
              }}
              className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
              style={{ color: 'var(--color-text-primary)', backgroundColor: 'transparent' }}
              title="Zoom Out"
            >
              <ZoomOut className="w-5 h-5" />
            </button>
            <span className="text-sm min-w-[60px] text-center" style={{ color: 'var(--color-text-secondary)' }}>
              {Math.round(pdfViewer.zoom * 100)}%
            </span>
            <button
              onClick={() => {
                const newZoom = Math.min(pdfViewer.zoom + 0.1, 3)
                updatePDFViewer({ zoom: newZoom })
                zoomPluginInstance.zoomTo(newZoom)
              }}
              className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
              style={{ color: 'var(--color-text-primary)', backgroundColor: 'transparent' }}
              title="Zoom In"
            >
              <ZoomIn className="w-5 h-5" />
            </button>
          </div>
          
          {/* Separator */}
          <div className="w-px h-6" style={{ backgroundColor: 'var(--color-border)' }} />
          
          {/* Rotate */}
          <button
            onClick={() => {
              // @ts-ignore
              rotatePluginInstance.rotate?.()
            }}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
            style={{ color: 'var(--color-text-primary)', backgroundColor: 'transparent' }}
            title="Rotate"
          >
            <RotateCw className="w-5 h-5" />
          </button>
          
          {/* Scroll Mode Toggle */}
          <div className="flex items-center gap-2 px-3 py-1.5 rounded-lg" style={{ backgroundColor: 'var(--color-surface-hover)', border: '1px solid var(--color-border)' }}>
            <button
              onClick={() => {
                updatePDFViewer({ scrollMode: 'single' })
                scrollModePluginInstance.switchScrollMode(ScrollMode.Page)
              }}
              className={`px-3 py-1 rounded text-sm font-medium transition-all ${
                pdfViewer.scrollMode === 'single' ? 'shadow-sm' : ''
              }`}
              style={{
                backgroundColor: pdfViewer.scrollMode === 'single' ? 'var(--color-primary)' : 'transparent',
                color: pdfViewer.scrollMode === 'single' ? 'var(--color-text-inverse)' : 'var(--color-text-secondary)'
              }}
              title="Single Page Mode"
            >
              One Page
            </button>
            <button
              onClick={() => {
                updatePDFViewer({ scrollMode: 'continuous' })
                scrollModePluginInstance.switchScrollMode(ScrollMode.Vertical)
              }}
              className={`px-3 py-1 rounded text-sm font-medium transition-all ${
                pdfViewer.scrollMode === 'continuous' ? 'shadow-sm' : ''
              }`}
              style={{
                backgroundColor: pdfViewer.scrollMode === 'continuous' ? 'var(--color-primary)' : 'transparent',
                color: pdfViewer.scrollMode === 'continuous' ? 'var(--color-text-inverse)' : 'var(--color-text-secondary)'
              }}
              title="Continuous Scrolling Mode"
            >
              Scrolling
            </button>
          </div>
          
          {/* Separator */}
          <div className="w-px h-6" style={{ backgroundColor: 'var(--color-border)' }} />
          
          {/* Reading Mode Toggle */}
          <button
            onClick={toggleReadingMode}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
            style={{ 
              color: 'var(--color-text-primary)', 
              backgroundColor: pdfViewer.readingMode ? 'var(--color-primary-light)' : 'transparent'
            }}
            title="Toggle Reading Mode (M)"
          >
            <Eye className="w-5 h-5" />
          </button>
          
          {/* Separator */}
          <div className="w-px h-6" style={{ backgroundColor: 'var(--color-border)' }} />
          
          {/* Dark Mode Toggle */}
          <button
            onClick={toggleDarkMode}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
            style={{ 
              color: 'var(--color-text-primary)', 
              backgroundColor: pdfViewer.darkMode ? 'var(--color-primary-light)' : 'transparent'
            }}
            title={pdfViewer.darkMode ? 'Disable Dark Mode' : 'Enable Dark Mode'}
          >
            {pdfViewer.darkMode ? <Sun className="w-5 h-5" /> : <Moon className="w-5 h-5" />}
          </button>
          
          {/* Separator */}
          <div className="w-px h-6" style={{ backgroundColor: 'var(--color-border)' }} />
          
          {/* Highlight Color Picker Button */}
          <button
            ref={highlightColorButtonRef}
            onClick={(e) => {
              e.preventDefault()
              e.stopPropagation()
              setShowHighlightColorPopover(!showHighlightColorPopover)
            }}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center relative"
            style={{
              backgroundColor: showHighlightColorPopover ? 'var(--color-primary-light)' : 'transparent',
              color: showHighlightColorPopover ? 'var(--color-primary)' : 'var(--color-text-primary)',
            }}
            onMouseEnter={(e) => {
              if (!showHighlightColorPopover) e.currentTarget.style.backgroundColor = 'var(--color-surface-hover)'
            }}
            onMouseLeave={(e) => {
              if (!showHighlightColorPopover) e.currentTarget.style.backgroundColor = 'transparent'
            }}
            title={`Highlight Color: ${annotationColors.find(c => c.id === currentHighlightColor)?.name || 'yellow'}`}
          >
            <Palette className="w-5 h-5" />
            {/* Color indicator dot */}
            <div
              className="absolute bottom-1 right-1 w-2 h-2 rounded-full border border-white"
              style={{
                backgroundColor: currentHighlightColorHex,
                boxShadow: '0 0 0 1px rgba(0,0,0,0.1)'
              }}
            />
          </button>
          
          {/* Highlight Management Panel - moved next to Highlight Colors */}
          <button
            onClick={() => setShowHighlightPanel(!showHighlightPanel)}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
            style={{ 
              color: 'var(--color-text-primary)', 
              backgroundColor: showHighlightPanel ? 'var(--color-primary-light)' : 'transparent'
            }}
            title="Highlight Management"
          >
            <Highlighter className="w-5 h-5" />
          </button>

          {/* Notes Panel toggle.
              Before this existed, `setIsRightSidebarOpen(true)` was called from
              exactly one place in the app — the "Save Note" action inside the
              text-selection popover. Once a user closed the panel, the only way
              back was to select text and save another note, so existing notes
              became unreachable without creating a new one. This is the reopen
              affordance; it mirrors the Highlight Management toggle above so the
              two panels are discovered the same way. */}
          <button
            onClick={() => setIsRightSidebarOpen(!isRightSidebarOpen)}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
            style={{
              color: 'var(--color-text-primary)',
              backgroundColor: isRightSidebarOpen ? 'var(--color-primary-light)' : 'transparent'
            }}
            title={isRightSidebarOpen ? 'Hide Notes' : 'Show Notes'}
            aria-label={isRightSidebarOpen ? 'Hide notes panel' : 'Show notes panel'}
            aria-pressed={isRightSidebarOpen}
          >
            <StickyNote className="w-5 h-5" />
          </button>

          {/* Pen mode: write on the page with Apple Pencil, another stylus or a mouse */}
          <button
            onClick={() => useInkStore.getState().setMode(inkMode === 'on' ? 'off' : 'on')}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
            style={{
              color: 'var(--color-text-primary)',
              backgroundColor: inkMode === 'on' ? 'var(--color-primary-light)' : 'transparent'
            }}
            title={inkMode === 'on' ? 'Stop writing' : 'Write with pen'}
            aria-label={inkMode === 'on' ? 'Stop writing' : 'Write with pen'}
            aria-pressed={inkMode === 'on'}
          >
            <PenTool className="w-5 h-5" />
          </button>

          {/* Toggle Selection/Highlight (Finger mode) */}
          <button
            onClick={() => setSelectionEnabled((v) => !v)}
            className="p-2 rounded-lg transition-colors w-9 h-9 flex items-center justify-center"
            style={{ 
              color: selectionEnabled ? 'var(--color-text-primary)' : 'var(--color-primary)', 
              backgroundColor: selectionEnabled ? 'transparent' : 'var(--color-primary-light)'
            }}
            title={selectionEnabled ? 'Deactivate selection/highlight (Finger mode)' : 'Activate selection/highlight'}
            aria-pressed={!selectionEnabled}
          >
            <MousePointer className="w-5 h-5" />
          </button>
          </>
          )}
        </div>
        
        
        {/* OCR Banner */}
        {ocrStatus && ocrStatus !== 'not_needed' && (
          <OCRBanner
            status={ocrStatus as 'pending' | 'processing' | 'completed' | 'failed'}
            errorMessage={ocrError}
            onRetry={ocrCanRetry ? async () => {
              if (!document?.id) return
              const ok = await requestOCRProcess(document.id)
              if (ok) setOcrStatus('processing')
            } : undefined}
            onStartOCR={ocrStatus === 'pending' ? async () => {
              if (!document?.id) return
              const ok = await requestOCRProcess(document.id)
              if (ok) setOcrStatus('processing')
            } : undefined}
          />
        )}
        
        {/* PDF Viewer */}
        <div
          style={{
            flex: 1,
            position: 'relative', // anchors the pen palette
            overflow: 'hidden',
            // The desk the page sits on. Pure black against a near-white page
            // is the widest luminance gap a screen can produce, and this is the
            // surface users stare at for an hour. readerV3 warms it via
            // .rv-desk; the inline value stays as the current-theme fallback.
            backgroundColor: FEATURES.readerV3 ? undefined : 'var(--color-background, #000000)',
            borderLeft: '1px solid var(--color-border, #374151)',
            userSelect: selectionEnabled ? 'text' : 'none',
            cursor: selectionEnabled ? undefined as unknown as string : 'pointer'
          }}
          onContextMenu={handleContextMenu}
          className={`pdf-viewer-container ${pdfViewer.darkMode ? 'pdf-viewer-dark-mode' : ''}${FEATURES.readerV3 ? ' rv-desk' : ''}`}
        >
          {/* Override selection preview color - use neutral browser selection color, not highlight color */}
          <style>{`
            /* Override react-pdf-viewer highlight selection preview to use neutral color */
            /* Target all possible selection preview classes - but EXCLUDE saved highlights */
            .rpv-highlight__selected-area:not([data-saved-highlight]),
            .rpv-highlight__selected-area:not([data-saved-highlight]) *,
            [data-testid="highlight-selected-area"]:not([data-saved-highlight]),
            .rpv-core__viewer .rpv-highlight__selected-area:not([data-saved-highlight]),
            .rpv-core__viewer .rpv-highlight__selected-area:not([data-saved-highlight]) *,
            .pdf-viewer-container .rpv-highlight__selected-area:not([data-saved-highlight]),
            .pdf-viewer-container [class*="highlight"][class*="selected"]:not([data-saved-highlight]),
            .pdf-viewer-container [class*="selected"][class*="area"]:not([data-saved-highlight]),
            /* Target selection preview elements (not saved highlights) */
            .pdf-viewer-container [style*="background-color"]:not([data-highlight-id]):not([data-saved-highlight]) {
              background-color: rgba(0, 123, 255, 0.2) !important;
              color: inherit !important;
            }
            /* Ensure saved highlights (with data-highlight-id) keep their colors and don't show selection preview */
            .pdf-viewer-container [data-highlight-id],
            .pdf-viewer-container [data-saved-highlight="true"] {
              /* Let saved highlights use their assigned colors - don't override */
              /* Hide any selection preview overlays on saved highlights */
            }
            /* Hide selection preview when hovering over saved highlights */
            .pdf-viewer-container [data-saved-highlight="true"] ~ .rpv-highlight__selected-area,
            .pdf-viewer-container [data-highlight-id] ~ .rpv-highlight__selected-area {
              display: none !important;
            }
            
            /* Remove strikethrough and red bounding boxes from PDF text layer */
            .pdf-viewer-container .rpv-core__text-layer *,
            .pdf-viewer-container .rpv-core__text-layer-text,
            .pdf-viewer-container .rpv-core__text-layer-text * {
              text-decoration: none !important;
              text-decoration-line: none !important;
              -webkit-text-decoration: none !important;
              -moz-text-decoration: none !important;
              border: none !important;
              outline: none !important;
            }
            
            /* Prevent text clipping in PDF text layer */
            .pdf-viewer-container .rpv-core__text-layer,
            .pdf-viewer-container .rpv-core__text-layer-text,
            .pdf-viewer-container .rpv-core__text-layer-text span {
              overflow: visible !important;
              text-overflow: clip !important;
              white-space: normal !important;
              word-wrap: break-word !important;
              max-width: none !important;
            }
            
            /* Ensure highlight overlays don't clip text */
            .pdf-viewer-container [data-highlight-id],
            .pdf-viewer-container .rpv-highlight__area {
              overflow: visible !important;
              min-width: fit-content !important;
            }
            
            /* Remove any red borders or outlines */
            .pdf-viewer-container [style*="border"][style*="red"],
            .pdf-viewer-container [style*="outline"][style*="red"] {
              border: none !important;
              outline: none !important;
            }
          `}</style>
          <InkPalette />
          {isPDFjsReady ? (
            <Worker workerUrl={getPDFWorkerSrc()}>
              <Viewer
                fileUrl={documentUrl}
                plugins={plugins}
                initialPage={pdfViewer.currentPage - 1} // Convert 1-based to 0-based (zero-based index per docs)
                defaultScale={pdfViewer.zoom}
                initialRotation={pdfViewer.rotation}
                scrollMode={pdfViewer.scrollMode === 'single' ? ScrollMode.Page : ScrollMode.Vertical}
                onDocumentLoad={handleDocumentLoad}
                onPageChange={handlePageChange}
                onZoom={handleZoom}
                onRotate={handleRotate}
                {...(licenseKey ? { licenseKey } : {})}
                renderLoader={(percentages: number) => (
                  <div className="flex items-center justify-center h-full">
                    <div className="text-center">
                      <div className="animate-spin rounded-full h-12 w-12 border-b-2 mx-auto mb-4" style={{ borderColor: 'var(--color-primary)' }}></div>
                      <p className="text-lg mb-2" style={{ color: 'var(--color-text-secondary)' }}>
                        Loading PDF... {percentages}%
                      </p>
                    </div>
                  </div>
                )}
                renderError={(error: Error) => (
                  <div className="flex items-center justify-center h-full">
                    <div className="text-center">
                      <p className="text-lg mb-2 text-red-500">Failed to load PDF</p>
                      <p className="text-sm" style={{ color: 'var(--color-text-secondary)' }}>
                        {error.message}
                      </p>
                    </div>
                  </div>
                )}
              />
            </Worker>
          ) : (
            <div className="flex items-center justify-center h-full">
              <div className="text-center">
                <p className="text-lg mb-2" style={{ color: 'var(--color-text-secondary)' }}>
                  Initializing PDF viewer...
                </p>
                <p className="text-sm" style={{ color: 'var(--color-text-tertiary)' }}>
                  Please wait
                </p>
              </div>
            </div>
          )}
        </div>
      </div>
      
      {/* Context Menu */}
      {contextMenu && (
        <ContextMenu
          x={contextMenu.x}
          y={contextMenu.y}
          options={createAIContextMenuOptions(
            handleClarification,
            handleFurtherReading,
            handleSaveNote,
            handleIncludeInReview,
            isEditorialMode
          )}
          onClose={() => setContextMenu(null)}
        />
      )}
      
      {/* AudioWidget now rendered at ThemedApp level - visible in all modes */}
      
      {/* Highlight Color Popover */}
      <HighlightColorPopover
        isOpen={showHighlightColorPopover}
        onClose={() => setShowHighlightColorPopover(false)}
        selectedColor={currentHighlightColorHex}
        onColorSelect={(colorHex) => {
          setCurrentHighlightColorHex(colorHex)
          const matchedColor = annotationColors.find((color: any) => color.color === colorHex)
          if (matchedColor) {
            setCurrentHighlightColor(matchedColor.id)
          }
        }}
        triggerRef={highlightColorButtonRef}
      />
      
      {/* Highlight Management Panel */}
      {showHighlightPanel && (
        <HighlightManagementPanel
          isOpen={showHighlightPanel}
          highlights={highlights}
          onClose={() => setShowHighlightPanel(false)}
          onDeleteHighlight={async (id) => {
            try {
              await highlightService.deleteHighlight(id)
              setHighlights(prev => prev.filter(h => h.id !== id))
              setHasUnsavedChanges(true)
            } catch (error) {
              console.error('Error deleting highlight:', error)
            }
          }}
          onDeleteMultiple={async (ids) => {
            try {
              await Promise.all(ids.map(id => highlightService.deleteHighlight(id)))
              setHighlights(prev => prev.filter(h => !ids.includes(h.id)))
              setHasUnsavedChanges(true)
            } catch (error) {
              console.error('Error deleting highlights:', error)
            }
          }}
          onJumpToPage={(pageNumber) => {
            updatePDFViewer({ currentPage: pageNumber })
            pageNavigationPluginInstance.jumpToPage(pageNumber - 1)
          }}
          bookName={document?.name || 'Document'}
        />
      )}
      
      {/* Notes Panel */}
      {isRightSidebarOpen && (
        <NotesPanel
          isOpen={isRightSidebarOpen}
          bookName={document?.name || 'Document'}
          bookId={document?.id || ''}
          currentPage={pdfViewer.currentPage}
          onClose={() => setIsRightSidebarOpen(false)}
        />
      )}
      
      {/* Library Modal */}
      {showLibrary && (
        <Suspense fallback={null}>
          <ModernLibraryModal
            isOpen={showLibrary}
            onClose={() => setShowLibrary(false)}
            // PDFViewerV2 doesn't currently pass refreshTrigger; modal works without it.
          />
        </Suspense>
      )}
      
      {/* Document Upload Modal */}
      {showUpload && (
        <DocumentUpload
          onClose={() => setShowUpload(false)}
          onUploadComplete={() => {
            setShowUpload(false)
          }}
        />
      )}
      
    </>
  )
}
