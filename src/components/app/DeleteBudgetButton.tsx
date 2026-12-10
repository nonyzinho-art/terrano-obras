import { useState } from "react";
import { useNavigate } from "@tanstack/react-router";
import { Trash2 } from "lucide-react";
import { toast } from "sonner";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { useAccess } from "@/lib/access";
import { loadCloudData } from "@/lib/cloud-data";
import { getMeasurements, getReportsByWork, replaceData } from "@/lib/repository";
import { getSupabase } from "@/lib/supabase";
import type { Budget } from "@/lib/types";

/** Exclusão definitiva do orçamento (somente coordenação). */
export function DeleteBudgetButton({ budget }: { budget: Budget }) {
  const { profile, canWriteWork } = useAccess();
  const navigate = useNavigate();
  const [open, setOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const allowed =
    canWriteWork(budget.work_id) &&
    ["administrador", "diretor", "coordenador_obras"].includes(profile?.role ?? "");
  if (!allowed) return null;
  const measurements = getMeasurements(budget.id).filter(
    (m) => m.status === "aprovada" || m.status === "rascunho",
  ).length;
  const reports = getReportsByWork(budget.work_id).filter((r) => r.budget_id === budget.id).length;
  async function remove() {
    setBusy(true);
    setError("");
    try {
      const { error } = await getSupabase().rpc("delete_budget", { p_budget: budget.id });
      if (error) throw error;
      replaceData(await loadCloudData());
      toast.success("Orçamento excluído.");
      setOpen(false);
      void navigate({ to: "/orcamentos", search: { obra: budget.work_id } });
    } catch (e) {
      setError((e as { message?: string })?.message ?? "Não foi possível excluir o orçamento.");
    } finally {
      setBusy(false);
    }
  }
  return (
    <>
      <Button
        variant="outline"
        size="sm"
        className="border-danger/40 text-danger hover:bg-danger-soft hover:text-danger"
        onClick={() => setOpen(true)}
      >
        <Trash2 className="size-4" />
        Excluir orçamento
      </Button>
      <Dialog open={open} onOpenChange={(o) => !busy && setOpen(o)}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Excluir orçamento</DialogTitle>
            <DialogDescription>
              Excluir definitivamente "{budget.name}"? Não será possível desfazer.
            </DialogDescription>
          </DialogHeader>
          <ul className="list-disc space-y-1 pl-5 text-sm">
            <li>Itens, medições, adiantamentos e linha de base deste orçamento são apagados.</li>
            {measurements > 0 && (
              <li className="font-medium text-danger">
                {measurements} medição(ões) deste orçamento serão apagadas.
              </li>
            )}
            <li>Se ele veio de uma cotação aprovada, a cotação também é excluída.</li>
            <li>
              Diários e fotos continuam na obra
              {reports > 0 ? ` (${reports} diário(s) deixam de apontar para este orçamento)` : ""}.
            </li>
          </ul>
          {error && (
            <p role="alert" className="text-sm text-danger">
              {error}
            </p>
          )}
          <div className="flex justify-end gap-2">
            <Button variant="outline" disabled={busy} onClick={() => setOpen(false)}>
              Voltar
            </Button>
            <Button variant="destructive" disabled={busy} onClick={() => void remove()}>
              {busy ? "Excluindo…" : "Excluir definitivamente"}
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </>
  );
}
