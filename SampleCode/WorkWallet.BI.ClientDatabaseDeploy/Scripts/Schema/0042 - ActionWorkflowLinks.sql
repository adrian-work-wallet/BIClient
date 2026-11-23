-- Additive, non-breaking API change: Actions raised on Audits (ActionTypeCode 1) and Assets
-- (ActionTypeCode 8) now link to the inspection, observation and workflow component (question)
-- they were raised from. All four are NULL when the action has no such link (and for other
-- action types).
--
-- Only the link keys are stored, never answer/score values: the keys never change after an action
-- is created, whereas answers change via the Audits/AssetInspections2 datasets on their own sync
-- cycles, so they are joined at query time.
--
-- InspectionWorkflowComponentType_key references the generic lookup created in 0037.

IF NOT EXISTS(SELECT 1 FROM sys.columns WHERE [Name] = N'InspectionId' AND object_id = OBJECT_ID(N'mart.[Action]'))
BEGIN

    ALTER TABLE mart.[Action]
    ADD
        InspectionId uniqueidentifier NULL -- allow NULLs; Audits: the AuditId, Assets: the asset inspection that originally raised the observation
        ,ObservationId uniqueidentifier NULL -- allow NULLs; Assets only: the asset observation/defect the action belongs to
        ,WorkflowComponentId uniqueidentifier NULL -- allow NULLs; the workflow component (question) the action was raised from
        ,InspectionWorkflowComponentType_key int NULL -- allow NULLs (null whenever WorkflowComponentId is null)
        CONSTRAINT [FK_mart.Action_mart.InspectionWorkflowComponentType_InspectionWorkflowComponentType_key] FOREIGN KEY REFERENCES mart.InspectionWorkflowComponentType (InspectionWorkflowComponentType_key);

END

GO
